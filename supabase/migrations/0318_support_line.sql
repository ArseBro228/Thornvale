-- v0.41.1: a private line between every player and the administration.
--
-- One line for each hero (support_lines), with everything said on it (support_messages). The player sees only their own
-- and only "the administration" on the other end; admins see all of them and who answered. A muted hero can write here, and so
-- can a banned one: this is where they ask why. Nobody reads the tables directly, everything goes through the functions below.
--
-- It runs in one transaction and may be run again.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. Tables
-- ------------------------------------------------------------------------------------------------

create table if not exists public.support_lines (
  character_id uuid primary key references public.characters(id) on delete cascade,
  waiting      boolean not null default false,        -- the last word is the player's, and nobody has closed the line
  closed_at    timestamptz,                           -- settled; the next line of either side opens it again
  closed_by    text,
  last_at      timestamptz not null default now(),
  hero_seen    bigint not null default 0,             -- the last message the player has seen
  created_at   timestamptz not null default now()
);
create index if not exists support_lines_last on public.support_lines (last_at desc);
create index if not exists support_lines_waiting on public.support_lines (last_at) where waiting;

create table if not exists public.support_messages (
  id           bigint generated always as identity primary key,
  character_id uuid not null references public.support_lines(character_id) on delete cascade,
  admin_name   text,                                  -- who answered; null = the player wrote it
  body         text not null check (body <> ''),
  created_at   timestamptz not null default now()
);
create index if not exists support_messages_line on public.support_messages (character_id, id desc);

alter table public.support_lines enable row level security;
alter table public.support_messages enable row level security;
revoke all on public.support_lines, public.support_messages from public, anon, authenticated;

-- ------------------------------------------------------------------------------------------------
-- 2. The player's side
-- ------------------------------------------------------------------------------------------------

-- The caller's hero, also a banned one (my_character() hides those).
create or replace function public.support_hero() returns public.characters
 language plpgsql stable security definer set search_path to 'public' as $f$
declare c public.characters;
begin
  select * into c from public.characters where user_id = auth.uid();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  return c;
end $f$;

-- How many answers the player has not seen.
create or replace function public.support_new(p_hero uuid) returns int
 language plpgsql stable security definer set search_path to 'public' as $f$
declare seen bigint;
begin
  select hero_seen into seen from public.support_lines where character_id = p_hero;
  if seen is null then return 0; end if;
  return (select count(*) from public.support_messages where character_id = p_hero and id > seen and admin_name is not null);
end $f$;

-- The caller's own line, the newest 50 messages, or 50 older than p_before.
create or replace function public.support_state(p_before bigint default null) returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $f$
declare c public.characters := public.support_hero(); l public.support_lines; m jsonb;
begin
  select * into l from public.support_lines where character_id = c.id;
  select jsonb_agg(jsonb_build_object('id', x.id, 'admin', x.admin_name is not null, 'body', x.body, 'at', x.created_at) order by x.id) into m
    from (select * from public.support_messages where character_id = c.id and (p_before is null or id < p_before) order by id desc limit 50) x;
  return jsonb_build_object('messages', coalesce(m, '[]'::jsonb), 'new', public.support_new(c.id), 'closed', l.closed_at is not null,
    'more', exists (select 1 from public.support_messages where character_id = c.id and id < (m -> 0 ->> 'id')::bigint));
end $f$;

create or replace function public.support_say(p_body text) returns void
 language plpgsql security definer set search_path to 'public' as $f$
declare
  c public.characters := public.support_hero(); l public.support_lines; b text := btrim(coalesce(p_body, ''), E' \t\r\n');
  longest constant int := 1000; a_minute constant int := 6; unanswered constant int := 20; n int;
begin
  if b = '' then raise exception 'Write something first' using detail = public.err_ev('e_support_empty', '[]'::jsonb); end if;
  if char_length(b) > longest then raise exception 'At most % characters in one message', longest using detail = public.err_ev('e_support_long', jsonb_build_array(longest)); end if;
  insert into public.support_lines (character_id) values (c.id) on conflict do nothing;
  select * into l from public.support_lines where character_id = c.id for update;
  if (select count(*) from public.support_messages where character_id = c.id and admin_name is null and created_at > now() - interval '1 minute') >= a_minute then
    raise exception 'That was a lot at once. Wait a minute' using detail = public.err_ev('e_support_fast', '[]'::jsonb);
  end if;
  select count(*) into n from public.support_messages
   where character_id = c.id and id > coalesce((select max(id) from public.support_messages where character_id = c.id and admin_name is not null), 0);
  if n >= unanswered then raise exception 'Your messages have arrived. Wait for an answer before you write more' using detail = public.err_ev('e_support_wait', '[]'::jsonb); end if;

  insert into public.support_messages (character_id, body) values (c.id, b);
  update public.support_lines set waiting = true, closed_at = null, closed_by = null, last_at = now() where character_id = c.id;
  -- `fresh`: nobody was waiting on this line before, so it is news and not the next sentence.
  perform public.rt_send('tv:admin', 'support', jsonb_build_object('hero', c.id, 'name', c.name, 'fresh', not l.waiting));
end $f$;

-- The player has the line open: everything up to p_id is seen.
create or replace function public.support_seen(p_id bigint) returns void
 language plpgsql security definer set search_path to 'public' as $f$
declare c public.characters := public.support_hero();
begin
  update public.support_lines l set hero_seen = least(p_id, (select max(m.id) from public.support_messages m where m.character_id = c.id))
   where l.character_id = c.id and l.hero_seen < p_id;
end $f$;

-- The heartbeat says when there is an answer.
select pg_temp.patch('public.pulse()', $a$    'war', public.war_stamp(c.id),$a$, $b$    'support', public.support_new(c.id),   /* v0411 */
    'war', public.war_stamp(c.id),$b$);
insert into public.play_rules (fn, kind) values ('support_state', 'read') on conflict do nothing;

-- ------------------------------------------------------------------------------------------------
-- 3. The admins' side
-- ------------------------------------------------------------------------------------------------

create or replace function public.admin_support_waiting() returns int
 language plpgsql stable security definer set search_path to 'public' as $f$
begin
  perform public.admin_check();
  return (select count(*) from public.support_lines where waiting);
end $f$;

-- p_filter: waiting (the longest wait first), open, closed, all (the newest first).
create or replace function public.admin_support_list(p_filter text default 'waiting', p_query text default '') returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $f$
declare q text := lower(btrim(coalesce(p_query, '')));
begin
  perform public.admin_check();
  return jsonb_build_object(
    'waiting', (select count(*) from public.support_lines where waiting),
    'lines', coalesce((select jsonb_agg(to_jsonb(x) - 'rank' order by x.rank) from (
      select l.character_id as hero, c.name, c.level, l.waiting, l.closed_at is not null as closed, l.last_at,
             coalesce(c.banned_until > now(), false) as banned, coalesce(c.muted_until > now(), false) as muted, coalesce(c.seen_at > now() - interval '5 minutes', false) as online,
             left(m.body, 140) as body, m.admin_name as by,
             row_number() over (order by case when p_filter = 'waiting' then l.last_at end, l.last_at desc, l.character_id) as rank
        from public.support_lines l join public.characters c on c.id = l.character_id
        cross join lateral (select s.body, s.admin_name from public.support_messages s where s.character_id = l.character_id order by s.id desc limit 1) m
       where case p_filter when 'waiting' then l.waiting when 'open' then l.closed_at is null when 'closed' then l.closed_at is not null else true end
         and (q = '' or position(q in lower(c.name)) > 0)
       order by rank limit 100) x), '[]'::jsonb));
end $f$;

-- One line, the newest 50 messages or 50 older than p_before. A hero who never wrote has an empty one: an admin may begin.
create or replace function public.admin_support_line(p_char uuid, p_before bigint default null) returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $f$
declare c public.characters; l public.support_lines; m jsonb;
begin
  perform public.admin_check();
  c := public.admin_target(p_char);
  select * into l from public.support_lines where character_id = c.id;
  select jsonb_agg(jsonb_build_object('id', x.id, 'admin', x.admin_name is not null, 'by', x.admin_name, 'body', x.body, 'at', x.created_at) order by x.id) into m
    from (select * from public.support_messages where character_id = c.id and (p_before is null or id < p_before) order by id desc limit 50) x;
  return jsonb_build_object('hero', c.id, 'name', c.name, 'level', c.level, 'banned', coalesce(c.banned_until > now(), false), 'muted', coalesce(c.muted_until > now(), false),
    'online', coalesce(c.seen_at > now() - interval '5 minutes', false), 'waiting', coalesce(l.waiting, false), 'closed', l.closed_at is not null, 'closed_by', l.closed_by,
    'seen', coalesce(l.hero_seen, 0), 'messages', coalesce(m, '[]'::jsonb),
    'more', exists (select 1 from public.support_messages where character_id = c.id and id < (m -> 0 ->> 'id')::bigint));
end $f$;

create or replace function public.admin_support_say(p_char uuid, p_body text) returns void
 language plpgsql security definer set search_path to 'public' as $f$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char); b text := btrim(coalesce(p_body, ''), E' \t\r\n'); longest constant int := 2000;
begin
  if b = '' then raise exception 'Write something first' using detail = public.err_ev('e_support_empty', '[]'::jsonb); end if;
  if char_length(b) > longest then raise exception 'At most % characters in one message', longest using detail = public.err_ev('e_support_long', jsonb_build_array(longest)); end if;
  insert into public.support_lines (character_id) values (c.id) on conflict do nothing;
  perform 1 from public.support_lines where character_id = c.id for update;
  insert into public.support_messages (character_id, admin_name, body) values (c.id, who, b);
  update public.support_lines set waiting = false, closed_at = null, closed_by = null, last_at = now() where character_id = c.id;
  perform public.poke(c.id, 'support');
  perform public.rt_send('tv:admin', 'support', jsonb_build_object('hero', c.id, 'name', c.name, 'fresh', false));
end $f$;

-- Settled (it leaves the list of those who wait), or open again.
create or replace function public.admin_support_close(p_char uuid, p_closed boolean default true) returns void
 language plpgsql security definer set search_path to 'public' as $f$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char);
begin
  update public.support_lines l set closed_at = case when p_closed then now() end, closed_by = case when p_closed then who end,
         waiting = not p_closed and (select m.admin_name is null from public.support_messages m where m.character_id = c.id order by m.id desc limit 1)
   where l.character_id = c.id;
  perform public.rt_send('tv:admin', 'support', jsonb_build_object('hero', c.id, 'name', c.name, 'fresh', false));
end $f$;

-- ------------------------------------------------------------------------------------------------
-- 4. Data: what a player takes along, what goes with time, what a hero who leaves takes away
-- ------------------------------------------------------------------------------------------------

select pg_temp.patch('public.export_my_data()', $a$    'sanctions', (select jsonb_agg($a$,
  $b$    'support', (select jsonb_agg(jsonb_build_object('from', case when s.admin_name is null then 'you' else 'administration' end, 'text', s.body, 'at', s.created_at) order by s.id) from public.support_messages s where s.character_id = c.id),
    'sanctions', (select jsonb_agg($b$);

-- Half a year after the last word a line goes, unless the player still waits for an answer.
select pg_temp.patch('public.retention_sweep(integer)', $a$    ['contracts', $q$delete$a$,
  $b$    ['support', $q$delete from public.support_lines where character_id in (select character_id from public.support_lines where not waiting and last_at < now() - interval '180 days' limit $1)$q$],
    ['contracts', $q$delete$b$);

-- The hero's own line goes with the hero. Who once was an admin leaves the answers, without the name.
select pg_temp.patch('public.hero_leaves(uuid)', $a$  update public.admin_chat set author = gone where character_id = c.id;$a$,
  $b$  update public.admin_chat set author = gone where character_id = c.id;
  update public.support_messages set admin_name = gone where admin_name = c.name;
  update public.support_lines set closed_by = gone where closed_by = c.name;$b$);

-- ------------------------------------------------------------------------------------------------
-- Rights
-- ------------------------------------------------------------------------------------------------
revoke all on function public.support_hero(), public.support_new(uuid), public.support_state(bigint), public.support_say(text), public.support_seen(bigint),
  public.admin_support_waiting(), public.admin_support_list(text, text), public.admin_support_line(uuid, bigint), public.admin_support_say(uuid, text), public.admin_support_close(uuid, boolean)
  from public, anon, authenticated;
grant execute on function public.support_state(bigint), public.support_say(text), public.support_seen(bigint),
  public.admin_support_waiting(), public.admin_support_list(text, text), public.admin_support_line(uuid, bigint), public.admin_support_say(uuid, text), public.admin_support_close(uuid, boolean)
  to authenticated;

-- ---- Ukrainian (written by scripts/l10n0318/gen.mjs) ----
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

-- Interface, patch notes and journal lines (33)
with t(k, uk, src) as (values
  ('Support: write to the administration', 'Підтримка: написати адміністрації', 'Support: write to the administration'),
  ('Write to support', 'Написати в підтримку', 'Write to support'),
  ('Your private line to the administration. Say what happened, where, and what you expected. Nobody here will ever ask for your password.', 'Ваша приватна розмова з адміністрацією. Напишіть, що сталося, де саме і чого ви очікували. Тут ніхто ніколи не попросить ваш пароль.', 'Your private line to the administration. Say what happened, where, and what you expected. Nobody here will ever ask for your password.'),
  ('Your message to the administration', 'Ваше повідомлення адміністрації', 'Your message to the administration'),
  ('Something does not work, somebody treats you badly, or you have a question? Write it here.', 'Щось не працює, хтось вас ображає або у вас є запитання? Напишіть про це тут.', 'Something does not work, somebody treats you badly, or you have a question? Write it here.'),
  ('Only you and the administration can read this. The answer comes here, also when you are away.', 'Це можете прочитати лише ви та адміністрація. Відповідь прийде сюди, навіть коли вас немає в грі.', 'Only you and the administration can read this. The answer comes here, also when you are away.'),
  ('Conversation', 'Розмова', 'Conversation'),
  ('Show earlier messages', 'Показати попередні повідомлення', 'Show earlier messages'),
  ('Administration', 'Адміністрація', 'Administration'),
  ('Seen', 'Прочитано', 'Seen'),
  ('{0} of {1} characters', 'Символів: {0} з {1}', '{0} of {1} characters'),
  ('The administration has answered you. Open Support to read it.', 'Адміністрація відповіла вам. Відкрийте «Підтримку», щоб прочитати.', 'The administration has answered you. Open Support to read it.'),
  ('If you think this is a mistake, write to the administration here or on', 'Якщо ви вважаєте це помилкою, напишіть адміністрації тут або в', 'If you think this is a mistake, write to the administration here or on'),
  ('Your private line to the administration: questions, trouble, a complaint. Only you and the administration can read it.', 'Ваша приватна розмова з адміністрацією: запитання, проблеми, скарги. Її можете прочитати лише ви та адміністрація.', 'Your private line to the administration: questions, trouble, a complaint. Only you and the administration can read it.'),
  ('<strong>Need help?</strong> Open <strong>Support</strong> in the menu (under <strong>More</strong> on a phone) and write to the administration. It is a private line that only you and they can read, and it stays open to you when you are muted or banned. The answer comes there too, and a dot on Support shows it, also after you were away. Never write your password.', '<strong>Потрібна допомога?</strong> Відкрийте <strong>Підтримку</strong> в меню (на телефоні вона в розділі <strong>Ще</strong>) і напишіть адміністрації. Це приватна розмова, яку можете прочитати лише ви та адміністрація. Вона доступна вам і тоді, коли вам заборонено писати в чат або вас заблоковано. Відповідь приходить туди ж, а крапка біля «Підтримки» підкаже про неї, навіть якщо вас не було в грі. Ніколи не пишіть свій пароль.', '<strong>Need help?</strong> Open <strong>Support</strong> in the menu (under <strong>More</strong> on a phone) and write to the administration. It is a private line that only you and they can read, and it stays open to you when you are muted or banned. The answer comes there too, and a dot on Support shows it, also after you were away. Never write your password.'),
  ('{0} wrote to support.', 'Нове повідомлення в підтримку: {0}.', '{0} wrote to support.'),
  ('Every player has one private line to you. Players see your answers as “Administration”; only admins see who wrote them. The longest wait stands on top. Muted and banned players can write here too.', 'Кожен гравець має одну приватну розмову з вами. Гравці бачать ваші відповіді як «Адміністрація»; хто саме відповів, видно лише адміністраторам. Угорі той, хто чекає найдовше. Сюди можуть писати й ті, кому закрито чат, і заблоковані.', 'Every player has one private line to you. Players see your answers as “Administration”; only admins see who wrote them. The longest wait stands on top. Muted and banned players can write here too.'),
  ('All open', 'Усі відкриті', 'All open'),
  ('Closed', 'Закриті', 'Closed'),
  ('Nobody waits for an answer.', 'Ніхто не чекає на відповідь.', 'Nobody waits for an answer.'),
  ('Lv {0} · has not written yet', 'Рів. {0} · ще не писав(-ла)', 'Lv {0} · has not written yet'),
  ('← All', '← Усі', '← All'),
  ('Open hero', 'Відкрити героя', 'Open hero'),
  ('✔ Close', '✔ Закрити', '✔ Close'),
  ('Closed by {0}. It opens again when somebody writes.', 'Закрито ({0}). Розмова відкриється знову, коли хтось напише.', 'Closed by {0}. It opens again when somebody writes.'),
  ('Closed. It opens again when somebody writes.', 'Закрито. Розмова відкриється знову, коли хтось напише.', 'Closed. It opens again when somebody writes.'),
  ('Open again.', 'Знову відкрито.', 'Open again.'),
  ('This player has not written yet. What you send opens their line.', 'Цей гравець ще не писав. Ваше повідомлення почне розмову.', 'This player has not written yet. What you send opens their line.'),
  ('An Open Line', 'Відкрита лінія', 'An Open Line'),
  ('Support is new in the menu (on a phone under More): your own private line to the administration, like a chat for two. Only you and the administration can read it.', 'У меню з''явилася «Підтримка» (на телефоні вона в розділі «Ще»): ваша приватна розмова з адміністрацією, як чат на двох. Її можете прочитати лише ви та адміністрація.', 'Support is new in the menu (on a phone under More): your own private line to the administration, like a chat for two. Only you and the administration can read it.'),
  ('The answer comes to the same place. A message and a dot on Support tell you about it, also when you were away.', 'Відповідь приходить туди ж. Про неї скажуть повідомлення і крапка біля «Підтримки», навіть якщо вас не було в грі.', 'The answer comes to the same place. A message and a dot on Support tell you about it, also when you were away.'),
  ('Support stays open when you are muted or banned, so you can ask why.', '«Підтримка» доступна й тоді, коли вам закрито чат або вас заблоковано, тож ви можете запитати чому.', 'Support stays open when you are muted or banned, so you can ask why.'),
  ('“Download my data” holds this conversation too, and it goes with your account when you delete it.', '«Завантажити мої дані» містить і цю розмову, а разом з акаунтом вона видаляється.', '“Download my data” holds this conversation too, and it goes with your account when you delete it.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.41.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (4)
with t(k, uk, src) as (values
  ('e_support_empty', 'Спершу щось напишіть', 'Write something first'),
  ('e_support_fast', 'Забагато повідомлень одразу. Зачекайте хвилину', 'That was a lot at once. Wait a minute'),
  ('e_support_long', 'Не більше {0} символів в одному повідомленні', 'At most {0} characters in one message'),
  ('e_support_wait', 'Ваші повідомлення дійшли. Дочекайтеся відповіді, перш ніж писати ще', 'Your messages have arrived. Wait for an answer before you write more')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.41.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
