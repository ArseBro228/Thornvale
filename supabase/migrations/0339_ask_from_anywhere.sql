-- Guilds that are easy to find, and requests that end.
--
--   1. guild_request() works from everywhere: asking to join, and joining an open guild. Founding stays at a Guild hall. A guild that does not
--      take heroes of this side says so at once, and what reaches the leader unasked goes through contact_gate() like every other request.
--   2. guild_join_now() holds the row of the guild while somebody joins: a guild never has more members than guild_max_members(), and whoever joins
--      in the moment its last member leaves reads that the guild is gone.
--   3. guild_list() says on which day somebody of a guild was here last, and names the guilds of this week first. my_guild() says it of every member (`seen_at`). A day, never an hour.
--   4. A request nobody answers falls away after guild_ask_days() days (the hourly sweep), and the hero reads it in the journal.
--
-- It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---- 1. Asking from everywhere
create or replace function public.guild_ask_days() returns integer language sql immutable set search_path to 'public' as $$ select 7 $$;
revoke all on function public.guild_ask_days() from public, anon, authenticated;

create or replace function public.guild_request(p_guild uuid) returns text
 language plpgsql security definer set search_path to 'public'
as $function$
declare c public.characters := public.my_hero(); g public.guilds; boss uuid;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if exists (select 1 from public.guild_members where character_id = c.id) then raise exception 'Leave your guild first' using detail = public.err_ev('e_leave_guild_first', '[]'::jsonb); end if;
  select * into g from public.guilds where id = p_guild;
  if g.id is null then raise exception 'No such guild' using detail = public.err_ev('e_no_such_guild', '[]'::jsonb); end if;
  if g.open then
    perform public.guild_join_now(c.id, g.id);
    return 'joined';
  end if;
  if not public.guild_side_ok(g.id, c.id) then
    raise exception '% only takes heroes of %', g.name, (select s.name from public.sides s where s.id = g.side)
      using detail = public.err_ev('e_guild_other_side', jsonb_build_array(g.name, (select s.name from public.sides s where s.id = g.side)));
  end if;
  if exists (select 1 from public.guild_requests where character_id = c.id and guild_id = g.id) then
    raise exception 'You already asked to join %', g.name using detail = public.err_ev('e_already_asked_join', jsonb_build_array(g.name));
  end if;
  if (select count(*) from public.guild_requests where character_id = c.id) >= 3 then
    raise exception 'You can ask at most 3 guilds at once. Withdraw a request first' using detail = public.err_ev('e_can_ask_at_most', '[]'::jsonb);
  end if;
  select m.character_id into boss from public.guild_members m where m.guild_id = g.id and m.rank = 'leader';
  if public.blocked_between(c.id, boss) then raise exception 'You can''t contact % (blocked)', g.name using detail = public.err_ev('e_blocked_hero', jsonb_build_array(g.name)); end if;
  insert into public.guild_requests (character_id, guild_id) values (c.id, g.id);
  if boss is null or public.contact_gate(c.id, boss, g.name, 'guild_ask') then
    perform public.guild_note(g.id, format('%s (level %s) asks to join.', c.name, c.level));
  end if;
  return 'asked';
end $function$;

-- ---- 2. One at a time through the door
select pg_temp.patch('public.guild_join_now(uuid,uuid)'::regprocedure, $a$begin
  if not public.guild_side_ok($a$, $b$begin
  perform 1 from public.guilds where id = p_guild for no key update;   /* v0339: its last member may be leaving, others may be joining */
  if not found then raise exception 'No such guild' using detail = public.err_ev('e_no_such_guild', '[]'::jsonb); end if;
  if not public.guild_side_ok($b$);
select pg_temp.patch('public.guild_join_now(uuid,uuid)'::regprocedure, $a$values (p_char, p_guild, 'member');$a$, $b$values (p_char, p_guild, 'member') on conflict (character_id) do nothing;
  if not found then
    select name into who from public.characters where id = p_char;
    raise exception '% is already in a guild', who using detail = public.err_ev('e_already_in_guild', jsonb_build_array(who));
  end if;$b$);

-- ---- 3. Who was here last, and when
create or replace function public.guild_list(p_search text default ''::text) returns jsonb
 language plpgsql stable security definer set search_path to 'public'
as $function$
declare s text := lower(btrim(coalesce(p_search, '')));
begin
  return (with rolls as (
      select m.guild_id, count(*) as n, round(avg(c.level)) as lvl, max(c.name) filter (where m.rank = 'leader') as boss, max(greatest(v.last_at, c.seen_at)) as seen
        from public.guild_members m join public.characters c on c.id = m.character_id left join public.hero_visits v on v.character_id = c.id group by m.guild_id),
    hits as (
      select g.*, coalesce(r.n, 0) as n, r.lvl, r.boss, r.seen, coalesce(r.seen > now() - interval '7 days', false) as living
        from public.guilds g left join rolls r on r.guild_id = g.id
       where s = '' or strpos(lower(g.name), s) > 0 or strpos(lower(g.tag), s) > 0
       order by living desc, n desc, g.name limit 100)
    select coalesce(jsonb_agg(jsonb_build_object(
        'id', h.id, 'name', h.name, 'tag', h.tag, 'motto', h.motto, 'color', h.color, 'open', h.open,
        'created_at', h.created_at, 'side', h.side, 'independent', h.independent,
        'members', h.n, 'max_members', public.guild_max_members(), 'leader', h.boss, 'leader_name', h.boss, 'avg_level', h.lvl,
        'seen', (h.seen at time zone 'utc')::date,
        'lands', (select coalesce(jsonb_agg(r.name order by r.sort), '[]'::jsonb) from public.regions r where r.owner_kind = 'guild' and r.owner_ref = h.id::text))
      order by h.living desc, h.n desc, h.name), '[]'::jsonb) from hits h);
end $function$;

select pg_temp.patch('public.my_guild()'::regprocedure, $a$'rank', gm.rank, 'joined_at', gm.joined_at)$a$,
  $b$'rank', gm.rank, 'joined_at', gm.joined_at, 'seen_at', (greatest(v.last_at, x.seen_at) at time zone 'utc')::date)   /* v0339: a day, no hour */$b$);
select pg_temp.patch('public.my_guild()'::regprocedure, $a$join public.characters x on x.id = gm.character_id where gm.guild_id = g.id),$a$,
  $b$join public.characters x on x.id = gm.character_id left join public.hero_visits v on v.character_id = x.id where gm.guild_id = g.id),$b$);
select pg_temp.patch('public.my_guild()'::regprocedure, $a$'created_at', r.created_at) order by r.created_at), '[]'::jsonb)
                       from public.guild_requests r join public.guilds g2$a$, $b$'created_at', r.created_at, 'until', r.created_at + make_interval(days => public.guild_ask_days())) order by r.created_at), '[]'::jsonb)
                       from public.guild_requests r join public.guilds g2$b$);
-- The name of a hero under a key that says so stays as the player chose it, whatever the language.
select pg_temp.patch('public.my_guild()'::regprocedure, $a$'class', x.class,
                     'created_at', r.created_at)$a$, $b$'class', x.class, 'hero_name', x.name,
                     'created_at', r.created_at)$b$);
select pg_temp.patch('public.my_guild()'::regprocedure, $a$where id = i.invited_by), 'at', i.created_at)$a$,
  $b$where id = i.invited_by), 'hero_name', (select name from public.characters where id = i.invited_by), 'at', i.created_at)$b$);

-- ---- 4. Requests that nobody answers
create or replace function public.guild_requests_fade(p_max integer default 500) returns setof uuid
 language plpgsql security definer set search_path to 'public'
as $function$
declare r record; quiet int; fits boolean;
begin
  for r in delete from public.guild_requests q using public.guilds g
            where g.id = q.guild_id and (q.character_id, q.guild_id) in (
              select x.character_id, x.guild_id from public.guild_requests x
               where x.created_at < now() - make_interval(days => public.guild_ask_days()) or not public.guild_side_ok(x.guild_id, x.character_id)
               order by x.created_at limit p_max)
           returning q.character_id, q.guild_id, g.name loop
    fits := public.guild_side_ok(r.guild_id, r.character_id);
    select extract(day from now() - max(greatest(v.last_at, c.seen_at)))::int into quiet
      from public.guild_members m join public.characters c on c.id = m.character_id left join public.hero_visits v on v.character_id = c.id where m.guild_id = r.guild_id;
    perform public.write_log(r.character_id, 'info', case
      when not fits then format('%s only takes heroes of its own side. Your request to join is withdrawn.', r.name)
      when quiet >= public.guild_ask_days() then format('Nobody of %s has been seen for %s days. Your request to join is withdrawn.', r.name, quiet)
      else format('%s did not answer in %s days. Your request to join is withdrawn.', r.name, public.guild_ask_days()) end);
    return next r.character_id;
  end loop;
end $function$;
revoke all on function public.guild_requests_fade(integer) from public, anon, authenticated;

select pg_temp.patch('public.retention_sweep(integer)'::regprocedure, $a$    ['auctions', $q$delete from$a$,
  $b$    ['guild_requests', $q$select * from public.guild_requests_fade($1)$q$],   /* v0339 */
    ['auctions', $q$delete from$b$);
-- ---- Ukrainian (written by npm run l10n -- 0339) ----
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

-- Interface, patch notes and journal lines (134)
with t(k, uk, src) as (values
  ('Three deeds: {0}.', 'Три справи: {0}.', 'Three deeds: {0}.'),
  ('Show all of the Day''s Embers', 'Показати всі Жарини дня', 'Show all of the Day''s Embers'),
  ('Fold the Day''s Embers', 'Згорнути Жарини дня', 'Fold the Day''s Embers'),
  ('To the hunting ground', 'До місця полювання', 'To the hunting ground'),
  ('Nothing to do yet', 'Поки нічого робити', 'Nothing to do yet'),
  ('Your story', 'Твоя історія', 'Your story'),
  ('Show fewer orders', 'Показати менше замовлень', 'Show fewer orders'),
  ('The chosen quest', 'Вибране завдання', 'The chosen quest'),
  ('Tasks of the court', 'Завдання двору', 'Tasks of the court'),
  ('Go to the court', 'До двору', 'Go to the court'),
  ('Hand it in from where you stand', 'Здати можна просто звідси', 'Hand it in from where you stand'),
  ('Hand it in at any Bounty board', 'Здай на будь-якій дошці винагород', 'Hand it in at any Bounty board'),
  ('Hand it in to: {0}', 'Кому здати: {0}', 'Hand it in to: {0}'),
  ('From: {0}', 'Від кого: {0}', 'From: {0}'),
  ('Ready', 'Готово', 'Ready'),
  ('New quest', 'Нове завдання', 'New quest'),
  ('Hand it in at the court', 'Здай при дворі', 'Hand it in at the court'),
  ('The beginner''s path', 'Шлях новачка', 'The beginner''s path'),
  ('What there is to try before you sail', 'Що варто спробувати, перш ніж відпливти', 'What there is to try before you sail'),
  ('All tasks of the court', 'Усі завдання двору', 'All tasks of the court'),
  ('Orders of the towns', 'Замовлення міст', 'Orders of the towns'),
  ('Hearthmoor Isle', 'Острів Гартмур', 'Hearthmoor Isle'),
  ('· ⚖ independent', '· ⚖ незалежна', '· ⚖ independent'),
  ('Upkeep a day', 'Утримання на день', 'Upkeep a day'),
  ('Show the first 3', 'Показати перших 3', 'Show the first 3'),
  ('Show on the map', 'Показати на мапі', 'Show on the map'),
  ('Show on the map: {0}', 'Показати на мапі: {0}', 'Show on the map: {0}'),
  ('Look at it', 'Переглянути', 'Look at it'),
  ('Nothing is built here yet', 'Тут ще нічого не збудовано', 'Nothing is built here yet'),
  ('Open: anyone can join without asking', 'Відкрита: вступити може кожен, без запиту', 'Open: anyone can join without asking'),
  ('Open: anyone can join without asking.', 'Відкрита: вступити може кожен, без запиту.', 'Open: anyone can join without asking.'),
  ('Whoever wants to join needs the yes of an officer.', 'Щоб вступити, потрібна згода офіцера.', 'Whoever wants to join needs the yes of an officer.'),
  ('A guild of {0}: it takes only heroes of this side.', 'Сторона гільдії: {0}. Вона приймає лише героїв цієї сторони.', 'A guild of {0}: it takes only heroes of this side.'),
  ('Independent: it answers to no crown and takes heroes of every side.', 'Незалежна: не кориться жодній короні й приймає героїв з усіх сторін.', 'Independent: it answers to no crown and takes heroes of every side.'),
  ('No side yet: the guild takes its side when its leader chooses one.', 'Сторони ще немає: гільдія стане на ту сторону, яку вибере її лідер.', 'No side yet: the guild takes its side when its leader chooses one.'),
  ('Founded on {0}.', 'Заснована {0}', 'Founded on {0}.'),
  ('Members who belong to another side: {0}', 'Учасників з іншої сторони: {0}', 'Members who belong to another side: {0}'),
  ('Change motto, colour and joining', 'Змінити девіз, колір і вступ', 'Change motto, colour and joining'),
  ('An independent guild answers to no crown, takes heroes of every side and keeps all its land income.', 'Незалежна гільдія не кориться жодній короні, приймає героїв з усіх сторін і залишає собі весь дохід зі своїх земель.', 'An independent guild answers to no crown, takes heroes of every side and keeps all its land income.'),
  ('Declare independence', 'Проголосити незалежність', 'Declare independence'),
  ('A guild of a kingdom fights under its banner. Every member must belong to {0}.', 'Гільдія королівства б’ється під його стягом. Усі учасники мають належати до цієї сторони: {0}.', 'A guild of a kingdom fights under its banner. Every member must belong to {0}.'),
  ('{0} Swear to {1}', '{0} Присягнути: {1}', '{0} Swear to {1}'),
  ('Disband the guild', 'Розпустити гільдію', 'Disband the guild'),
  ('Break away', 'Порвати з короною', 'Break away'),
  ('Swear', 'Присягнути', 'Swear'),
  ('{0} offers an alliance for {1} days', '{0} пропонує союз на {1} дн.', '{0} offers an alliance for {1} days'),
  ('{0} offers a pact for {1} days', '{0} пропонує пакт на {1} дн.', '{0} offers a pact for {1} days'),
  ('An ally calls you to war', 'Союзник кличе тебе на війну', 'An ally calls you to war'),
  ('{0} offers peace', '{0} пропонує мир', '{0} offers peace'),
  ('guild wants to serve your crown|guilds want to serve your crown', 'гільдія хоче служити твоїй короні|гільдії хочуть служити твоїй короні|гільдій хочуть служити твоїй короні|гільдії хоче служити твоїй короні', 'guild wants to serve your crown|guilds want to serve your crown'),
  ('Break away from {0} for {1} gold? The treasury pays first, then your purse.', 'Порвати з короною ({0}) за {1} золота? Спершу платить скарбниця, потім твій гаманець.', 'Break away from {0} for {1} gold? The treasury pays first, then your purse.'),
  ('Break away from {0}? It is free for you.', 'Порвати з короною ({0})? Для тебе це безкоштовно.', 'Break away from {0}? It is free for you.'),
  ('Your guild then answers to no crown, takes heroes of every side and keeps all it earns in its lands. It can swear to a kingdom again after 7 days.', 'Тоді твоя гільдія не кориться жодній короні, приймає героїв з усіх сторін і залишає собі все, що заробляє на своїх землях. Знову присягнути королівству вона зможе через 7 днів.', 'Your guild then answers to no crown, takes heroes of every side and keeps all it earns in its lands. It can swear to a kingdom again after 7 days.'),
  ('Disband {0} for good? Every member is let go. The treasury, everything in the storehouse and the founding fee are gone; gold set aside for open orders goes back to those who posted them.', 'Розпустити {0} назавжди? Усіх учасників буде відпущено. Скарбниця, усе на складі й внесок за заснування пропадуть; золото, відкладене на відкриті замовлення, повернеться тим, хто їх розмістив.', 'Disband {0} for good? Every member is let go. The treasury, everything in the storehouse and the founding fee are gone; gold set aside for open orders goes back to those who posted them.'),
  ('{0} asks to join', '{0} проситься до гільдії', '{0} asks to join'),
  ('hero asks to join|heroes ask to join', 'герой проситься до гільдії|герої просяться до гільдії|героїв просяться до гільдії|героя проситься до гільдії', 'hero asks to join|heroes ask to join'),
  ('Show all {0} who ask', 'Показати всіх, хто проситься: {0}', 'Show all {0} who ask'),
  ('Independence, leaving, disbanding', 'Незалежність, вихід, розпуск', 'Independence, leaving, disbanding'),
  ('Leave the guild', 'Вийти з гільдії', 'Leave the guild'),
  ('Leave {0}? What you gave stays with the guild. You can ask any guild again at once.', 'Вийти з гільдії {0}? Твої внески лишаються їй. Проситися до будь-якої гільдії знову можна одразу.', 'Leave {0}? What you gave stays with the guild. You can ask any guild again at once.'),
  ('Possible again in {0}', 'Знову можна через {0}', 'Possible again in {0}'),
  ('Last here', 'Востаннє', 'Last here'),
  ('Manage', 'Керувати', 'Manage'),
  ('Manage: {0}', 'Керувати: {0}', 'Manage: {0}'),
  ('today', 'сьогодні', 'today'),
  ('yesterday', 'вчора', 'yesterday'),
  ('Accept: {0}', 'Прийняти: {0}', 'Accept: {0}'),
  ('Refuse: {0}', 'Відхилити: {0}', 'Refuse: {0}'),
  ('You can ask any guild to take you, from wherever you are.', 'Попроситися можна до будь-якої гільдії, звідки завгодно.', 'You can ask any guild to take you, from wherever you are.'),
  ('You asked', 'Запит надіслано', 'You asked'),
  ('Join {0}', 'Вступити: {0}', 'Join {0}'),
  ('Ask to join {0}', 'Попросити вступу: {0}', 'Ask to join {0}'),
  ('A guild of your own', 'Власна гільдія', 'A guild of your own'),
  ('You found a guild at a Guild hall. It costs {0} gold and needs level {1}.', 'Гільдію засновують у залі гільдії. Це коштує {0} золота й потребує {1} рівня.', 'You found a guild at a Guild hall. It costs {0} gold and needs level {1}.'),
  ('🚶 To the Guild hall in {0}{1}', '🚶 До зали гільдії: {0}{1}', '🚶 To the Guild hall in {0}{1}'),
  ('Tag', 'Тег', 'Tag'),
  ('Names must be written in English (Latin letters A-Z). You become its leader.', 'Назву й тег пиши англійською (латинські літери A-Z). Лідером станеш ти.', 'Names must be written in English (Latin letters A-Z). You become its leader.'),
  ('Found the guild', 'Заснувати гільдію', 'Found the guild'),
  ('None of them takes heroes of your side yet.', 'Жодна з них поки не приймає героїв твоєї сторони.', 'None of them takes heroes of your side yet.'),
  ('Guilds of other sides', 'Гільдії інших сторін', 'Guilds of other sides'),
  ('Guilds of every side', 'Гільдії всіх сторін', 'Guilds of every side'),
  ('First you choose a side. Then you can ask any guild of it.', 'Спершу вибери сторону. Тоді зможеш попроситися до будь-якої її гільдії.', 'First you choose a side. Then you can ask any guild of it.'),
  ('Companies of heroes who share a chat, a storehouse and lands.', 'Товариства героїв зі спільним чатом, складом і землями.', 'Companies of heroes who share a chat, a storehouse and lands.'),
  ('No place is free.', 'Вільних місць немає.', 'No place is free.'),
  ('You asked three guilds already: withdraw a request first.', 'Ти вже просишся до трьох гільдій: спершу відклич один запит.', 'You asked three guilds already: withdraw a request first.'),
  ('Somebody was here today', 'Сьогодні тут хтось був', 'Somebody was here today'),
  ('Somebody was here this week', 'Цього тижня тут хтось був', 'Somebody was here this week'),
  ('Quiet for {0}', 'Тут тихо вже {0}', 'Quiet for {0}'),
  ('Quiet for a long time', 'Тут давно тихо', 'Quiet for a long time'),
  ('week|weeks', 'тиждень|тижні|тижнів|тижня', 'week|weeks'),
  ('month|months', 'місяць|місяці|місяців|місяця', 'month|months'),
  ('{0} invites you', '{0} запрошує тебе', '{0} invites you'),
  ('from {0}', 'від героя: {0}', 'from {0}'),
  ('You asked {0}', 'Ти просишся до гільдії: {0}', 'You asked {0}'),
  ('waiting for an officer, until {0}', 'відповісти має офіцер, запит діє до {0}', 'waiting for an officer, until {0}'),
  ('waiting for an officer', 'відповісти має офіцер', 'waiting for an officer'),
  ('Join a guild to talk here: ask one on the Guild page.', 'Щоб писати тут, вступи до гільдії: попросися на сторінці «Гільдія».', 'Join a guild to talk here: ask one on the Guild page.'),
  ('Pays for settlements and strategic points in lands your guild holds, and for their garrisons. Soldiers leave if it runs dry.', 'Оплачує поселення й стратегічні пункти на землях твоєї гільдії та їхні гарнізони. Якщо вона спорожніє, солдати підуть.', 'Pays for settlements and strategic points in lands your guild holds, and for their garrisons. Soldiers leave if it runs dry.'),
  ('Garrisons cost {0} gold a day. That is enough for {1}.', 'Гарнізони коштують {0} золота на день. Скарбниці вистачить на {1}.', 'Garrisons cost {0} gold a day. That is enough for {1}.'),
  ('Caravan toll: {0}% of the value of the trade goods outsiders carry into your lands ({1} held). It goes to the treasury.', 'Караванне мито: {0}% вартості товарів, які чужинці ввозять у ваші землі (їх у вас {1}). Воно йде до скарбниці.', 'Caravan toll: {0}% of the value of the trade goods outsiders carry into your lands ({1} held). It goes to the treasury.'),
  ('garrison {0}', 'гарнізон: {0}', 'garrison {0}'),
  ('· stash {0}', '· запас: {0}', '· stash {0}'),
  ('Hand out…', 'Видати…', 'Hand out…'),
  ('You have {0} gold.', 'У тебе {0} золота.', 'You have {0} gold.'),
  ('Hand out', 'Видати', 'Hand out'),
  ('Hand out: {0}', 'Видати: {0}', 'Hand out: {0}'),
  ('{0} in the storehouse', 'на складі: {0}', '{0} in the storehouse'),
  ('To whom', 'Кому', 'To whom'),
  ('{0} (you)', '{0} (ти)', '{0} (you)'),
  ('Give {0} gold to the treasury? It belongs to the guild then and does not come back to you.', 'Дати {0} золота до скарбниці? Тоді воно належить гільдії й до тебе не повернеться.', 'Give {0} gold to the treasury? It belongs to the guild then and does not come back to you.'),
  ('Guild orders', 'Замовлення гільдії', 'Guild orders'),
  ('{0} · {1} · {2} gold · {3}', '{0} · {1} · {2} золота · {3}', '{0} · {1} · {2} gold · {3}'),
  ('All ladders: the Hall of Names', 'Усі рейтинги: Зала імен', 'All ladders: the Hall of Names'),
  ('Alliance name', 'Назва союзу', 'Alliance name'),
  ('Alliance', 'Союз', 'Alliance'),
  ('War…', 'Війна…', 'War…'),
  ('Guilds of one kingdom cannot go to war with each other.', 'Гільдії одного королівства не можуть воювати між собою.', 'Guilds of one kingdom cannot go to war with each other.'),
  (' While it is open it takes {0} gold a day from the treasury, for at most {1} days.', ' Поки війна триває, щодня зі скарбниці йде {0} золота, щонайбільше {1} дн.', ' While it is open it takes {0} gold a day from the treasury, for at most {1} days.'),
  ('Offer an alliance: {0}', 'Запропонувати союз: {0}', 'Offer an alliance: {0}'),
  ('Offer a pact: {0}', 'Запропонувати пакт: {0}', 'Offer a pact: {0}'),
  ('Declare war: {0}', 'Оголосити війну: {0}', 'Declare war: {0}'),
  ('Join the war against {0}? You are at war with them until it ends, for at most {1} days.', 'Вступити у війну? Ваші вороги: {0}. Ви воюєте з ними, доки вона не скінчиться, щонайбільше {1} дн.', 'Join the war against {0}? You are at war with them until it ends, for at most {1} days.'),
  ('Enforce terms', 'Нав’язати умови', 'Enforce terms'),
  ('Buy: {0}', 'Купити: {0}', 'Buy: {0}'),
  ('To the world map', 'До мапи світу', 'To the world map'),
  ('Give {0} gold from the guild treasury to the crown of {1}? It does not come back.', 'Дати {0} золота зі скарбниці гільдії короні? Королівство: {1}. Воно не повернеться.', 'Give {0} gold from the guild treasury to the crown of {1}? It does not come back.'),
  ('Give {0} gold from your purse to the crown of {1}? It does not come back.', 'Дати {0} золота зі свого гаманця короні? Королівство: {1}. Воно не повернеться.', 'Give {0} gold from your purse to the crown of {1}? It does not come back.'),
  ('Grant {0} gold from the crown treasury to {1}? The crown treasury pays the upkeep of the kingdom.', 'Надати {0} золота зі скарбниці корони? Гільдія: {1}. Зі скарбниці корони оплачують утримання королівства.', 'Grant {0} gold from the crown treasury to {1}? The crown treasury pays the upkeep of the kingdom.'),
  ('The Guild tab, from anywhere; a Guild hall to found one', 'Вкладка «Гільдія», звідки завгодно; щоб заснувати свою, йди до зали гільдії', 'The Guild tab, from anywhere; a Guild hall to found one'),
  ('A <strong>guild</strong> is a company of adventurers. Once you have chosen your side you can ask any guild of it to take you, from wherever you are, on the Guild tab. To found one, walk to the <strong>Guild hall</strong> of any city.', '<strong>Гільдія</strong> це товариство шукачів пригод. Щойно вибереш свою сторону, можеш попроситися до будь-якої її гільдії звідки завгодно, на вкладці «Гільдія». Щоб заснувати власну, прийди до <strong>зали гільдії</strong> в будь-якому місті.', 'A <strong>guild</strong> is a company of adventurers. Once you have chosen your side you can ask any guild of it to take you, from wherever you are, on the Guild tab. To found one, walk to the <strong>Guild hall</strong> of any city.'),
  ('<strong>Joining:</strong> pick a guild in the list and ask. The list says when somebody of a guild was last there, and those of the last week stand first. An officer or the leader accepts or refuses, from anywhere. You can have 3 requests out at once; one that nobody answers for 7 days falls away, and your journal tells you. Open guilds take you at once. A guild holds up to 30 members, and you can be in one guild at a time.', '<strong>Вступ:</strong> вибери гільдію у списку й попросися. У списку видно, коли там востаннє хтось був, а гільдії, де були цього тижня, стоять першими. Офіцер або лідер приймає чи відхиляє запит звідки завгодно. Одночасно можна мати 3 запити; той, на який 7 днів ніхто не відповів, зникає, і журнал про це скаже. Відкриті гільдії приймають одразу. У гільдії може бути до 30 учасників, а ти можеш бути лише в одній.', '<strong>Joining:</strong> pick a guild in the list and ask. The list says when somebody of a guild was last there, and those of the last week stand first. An officer or the leader accepts or refuses, from anywhere. You can have 3 requests out at once; one that nobody answers for 7 days falls away, and your journal tells you. Open guilds take you at once. A guild holds up to 30 members, and you can be in one guild at a time.'),
  ('Nobody of {0} has been seen for {1} days. Your request to join is withdrawn.', 'У гільдії {0} уже {1} дн. нікого не було. Твій запит на вступ відкликано.', 'Nobody of {0} has been seen for {1} days. Your request to join is withdrawn.'),
  ('{0} did not answer in {1} days. Your request to join is withdrawn.', 'Гільдія {0} не відповіла за {1} дн. Твій запит на вступ відкликано.', '{0} did not answer in {1} days. Your request to join is withdrawn.'),
  ('{0} only takes heroes of its own side. Your request to join is withdrawn.', 'Гільдія {0} приймає лише героїв своєї сторони. Твій запит на вступ відкликано.', '{0} only takes heroes of its own side. Your request to join is withdrawn.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0339 migration'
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
