-- 0340: a piece of your own in the chat. Whoever reads the line sees its name, and a tap brings its card.
--   What is guaranteed: only what is in the hero's own bag or on the hero can be shown; what others see is the picture of that moment, whatever happens to the piece later;
--   one piece a line; every rule of the channel (muted, level, pause between two lines, membership) is the same as for words; a client that sends only words goes on as before.
--   The line itself carries the name and the rarity (`shown`); the whole picture (`item`) is asked for by a tap, through chat_item(), by those who may read the line. It goes with the line:
--   a channel keeps its last 200 to 500 lines.
-- One transaction, may be run again. New columns are empty for the lines that exist.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

alter table public.chat_messages add column if not exists shown jsonb, add column if not exists item jsonb;
alter table public.guild_chat    add column if not exists shown jsonb, add column if not exists item jsonb;
alter table public.party_chat    add column if not exists shown jsonb, add column if not exists item jsonb;
alter table public.place_chat    add column if not exists shown jsonb, add column if not exists item jsonb;

-- The picture of a piece of this hero: {shown: {n: name, r: rarity}, item: everything its card says}. Null when nothing is to be shown.
-- Without the name of the smith: a line may outlive the hero who made the piece.
create or replace function public.chat_shown(p_hero uuid, p_item bigint) returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $$
declare i public.inventory; j jsonb;
begin
  if p_item is null then return null; end if;
  select * into i from public.inventory where id = p_item and character_id = p_hero;
  if i.id is null then raise exception 'You can only show what is yours' using detail = public.err_ev('e_show_only_yours', '[]'::jsonb); end if;
  j := public.trade_item_json(i)::jsonb - array['id', 'locked', 'equipped', 'acquired_at', 'maker', 'maker_id'];
  return jsonb_build_object('shown', jsonb_build_object('n', j ->> 'name', 'r', j ->> 'rarity'), 'item', j);
end $$;
revoke all on function public.chat_shown(uuid, bigint) from public, anon, authenticated;

-- The four ways to say something take a piece along. The old form with words alone is the same function: its second argument is empty.
do $$
declare f text;
begin
  foreach f in array array['send_chat', 'guild_say', 'party_say', 'place_say'] loop
    if to_regprocedure(format('public.%s(text)', f)) is not null then
      execute format('alter function public.%I(text) rename to %I', f, f || '_0340');
      execute replace(pg_get_functiondef(format('public.%s_0340(text)', f)::regprocedure), f || '_0340(p_body text)', f || '(p_body text, p_item bigint DEFAULT NULL::bigint)');
      execute format('drop function public.%I(text)', f || '_0340');
    end if;
    execute format('revoke all on function public.%I(text, bigint) from public, anon', f);
    execute format('grant execute on function public.%I(text, bigint) to authenticated', f);
  end loop;
end $$;

select pg_temp.patch('public.send_chat(text, bigint)', E'declare c public.characters;', E'declare s jsonb; c public.characters;');
select pg_temp.patch('public.send_chat(text, bigint)', E'  if b = \'\' or char_length(b) > 280 then',
  E'  s := public.chat_shown(c.id, p_item);\n  b := coalesce(nullif(b, \'\'), left(\'[\' || (s #>> \'{shown,n}\') || \']\', 280), \'\');   -- a piece without a word: its name\n  if b = \'\' or char_length(b) > 280 then');
select pg_temp.patch('public.send_chat(text, bigint)', E'(character_id, author, body) values (c.id, c.name, public.chat_clean(b))', E'(character_id, author, body, shown, item) values (c.id, c.name, public.chat_clean(b), s -> \'shown\', s -> \'item\')');

select pg_temp.patch('public.place_say(text, bigint)', E'declare c public.characters;', E'declare s jsonb; c public.characters;');
select pg_temp.patch('public.place_say(text, bigint)', E'  if b = \'\' or char_length(b) > 280 then',
  E'  s := public.chat_shown(c.id, p_item);\n  b := coalesce(nullif(b, \'\'), left(\'[\' || (s #>> \'{shown,n}\') || \']\', 280), \'\');   -- a piece without a word: its name\n  if b = \'\' or char_length(b) > 280 then');
select pg_temp.patch('public.place_say(text, bigint)', E'(zone, character_id, author, body) values (c.location, c.id, c.name, public.chat_clean(b))', E'(zone, character_id, author, body, shown, item) values (c.location, c.id, c.name, public.chat_clean(b), s -> \'shown\', s -> \'item\')');

select pg_temp.patch('public.guild_say(text, bigint)', E'c public.characters; b text', E'c public.characters; s jsonb; b text');
select pg_temp.patch('public.guild_say(text, bigint)', E'  if b = \'\' then return; end if;',
  E'  s := public.chat_shown(c.id, p_item);\n  b := coalesce(nullif(b, \'\'), left(\'[\' || (s #>> \'{shown,n}\') || \']\', 280), \'\');   -- a piece without a word: its name\n  if b = \'\' then return; end if;');
select pg_temp.patch('public.guild_say(text, bigint)', E'(guild_id, character_id, author, body) values (m.guild_id, c.id, c.name, public.chat_clean(left(b, 280)))', E'(guild_id, character_id, author, body, shown, item) values (m.guild_id, c.id, c.name, public.chat_clean(left(b, 280)), s -> \'shown\', s -> \'item\')');

select pg_temp.patch('public.party_say(text, bigint)', E'  pid bigint;\n', E'  pid bigint;\n  s jsonb;\n');
select pg_temp.patch('public.party_say(text, bigint)', E'  if b = \'\' then raise',
  E'  s := public.chat_shown(c.id, p_item);\n  b := coalesce(nullif(b, \'\'), left(\'[\' || (s #>> \'{shown,n}\') || \']\', 280), \'\');   -- a piece without a word: its name\n  if b = \'\' then raise');
select pg_temp.patch('public.party_say(text, bigint)', E'(party_id, character_id, author, body) values (pid, c.id, c.name, public.chat_clean(left(b, 280)))', E'(party_id, character_id, author, body, shown, item) values (pid, c.id, c.name, public.chat_clean(left(b, 280)), s -> \'shown\', s -> \'item\')');

-- What goes over the live line: the name and the rarity, never the whole picture.
select pg_temp.patch('public.rt_chat_row()', E'begin\n  if tg_table_name = \'chat_messages\' then',
  E'begin\n  if tg_table_name <> \'admin_chat\' then   -- (the admins\' own channel has no pieces)\n    if new.shown is not null then msg := msg || jsonb_build_object(\'shown\', new.shown); end if;\n  end if;\n  if tg_table_name = \'chat_messages\' then');

-- The card of a piece that was shown in a line, for whoever may read the line.
create or replace function public.chat_item(p_channel text, p_line bigint) returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); j jsonb;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if p_channel = 'global' then select m.item into j from public.chat_messages m where m.id = p_line;
  elsif p_channel = 'guild' then select m.item into j from public.guild_chat m where m.id = p_line and m.guild_id = (select g.guild_id from public.guild_members g where g.character_id = c.id);
  elsif p_channel = 'party' then select m.item into j from public.party_chat m where m.id = p_line and m.party_id = (select t.party_id from public.party_members t where t.character_id = c.id);
  elsif p_channel = 'place' then select m.item into j from public.place_chat m where m.id = p_line and m.zone = c.location;
  end if;
  if j is null then raise exception 'That line is gone' using detail = public.err_ev('e_chat_line_gone', '[]'::jsonb); end if;
  return j;
end $$;
revoke all on function public.chat_item(text, bigint) from public, anon;
grant execute on function public.chat_item(text, bigint) to authenticated;

-- ---- Ukrainian (written by npm run l10n -- 0340) ----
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

-- Interface, patch notes and journal lines (26)
with t(k, uk, src) as (values
  ('Skip to the place', 'Перейти до місця', 'Skip to the place'),
  ('Skip to the screen', 'Перейти до екрана', 'Skip to the screen'),
  ('{0} (key {1})', '{0} (клавіша {1})', '{0} (key {1})'),
  ('You play as a guest.', 'Ти граєш гостем.', 'You play as a guest.'),
  ('Show it in the chat', 'Показати в чаті', 'Show it in the chat'),
  ('You show', 'Ти показуєш', 'You show'),
  ('Do not show it', 'Не показувати', 'Do not show it'),
  ('Add a word, if you like', 'Додай слово, якщо хочеш', 'Add a word, if you like'),
  ('See this piece', 'Роздивитися цю річ', 'See this piece'),
  ('Shown by {0}', '{0} показує', 'Shown by {0}'),
  ('This is how it was at the moment it was shown.', 'Такою річ була тієї миті, коли її показали.', 'This is how it was at the moment it was shown.'),
  ('No friends yet.', 'Друзів поки немає.', 'No friends yet.'),
  ('Add a hero by name, or tap one who stands where you are.', 'Додай героя за іменем або торкнись того, хто стоїть поруч із тобою.', 'Add a hero by name, or tap one who stands where you are.'),
  ('Find heroes near you', 'Знайти героїв поруч', 'Find heroes near you'),
  ('Invite to party', 'Запросити в загін', 'Invite to party'),
  ('Invite {0} to your party', 'Запросити {0} у твій загін', 'Invite {0} to your party'),
  ('Write to {0}', 'Написати: {0}', 'Write to {0}'),
  ('A letter costs a few coins and arrives in a minute.', 'Лист коштує кілька монет і приходить за хвилину.', 'A letter costs a few coins and arrives in a minute.'),
  ('Empty. Gather at mines, timberwoods and herb glades (marked on the World map), take hides, rags and essence from monsters, or dismantle gear from your bag (🔨).', 'Порожньо. Збирай у шахтах, лісах і на трав''яних галявинах (вони позначені на карті світу), бери шкури, ганчір''я та есенцію з монстрів або розбирай спорядження із сумки (🔨).', 'Empty. Gather at mines, timberwoods and herb glades (marked on the World map), take hides, rags and essence from monsters, or dismantle gear from your bag (🔨).'),
  ('No companions.', 'Супутників немає.', 'No companions.'),
  ('Hire one in the tavern of any city.', 'Найняти можна в таверні будь-якого міста.', 'Hire one in the tavern of any city.'),
  ('Go to the tavern', 'Іти до таверни', 'Go to the tavern'),
  ('{0} of {1} at your side', 'Поруч із тобою: {0} з {1}', '{0} of {1} at your side'),
  ('All {0} places are taken: send one back first.', 'Усі місця ({0}) зайняті: спершу відпусти когось.', 'All {0} places are taken: send one back first.'),
  ('Six crowns, and a border that moves with every monster slain on it.', 'Шість корон і кордон, який рухає кожне чудовисько, вбите на ньому.', 'Six crowns, and a border that moves with every monster slain on it.'),
  ('<strong>Keys:</strong> in a fight A attack or advance, R fall back, S skills (then 1-9 and 0), I items, D defend, B belt medicine, M belt mana potion, W skip the turn. Anywhere: 1 to 7 open the screens of the menu on the left, Enter goes to the chat and Esc out of it, P opens the pouch, K the Cooking & camp window, Esc closes a window. In the skill tree: + and − zoom, arrows move, 0 fits. Settings can switch the single letters and numbers off.', '<strong>Клавіші:</strong> у бою A атакувати або наблизитися, R відступити, S уміння (далі 1-9 і 0), I предмети, D захищатися, B ліки з пояса, M зілля мани з пояса, W пропустити хід. Будь-де: 1-7 відкривають екрани меню ліворуч, Enter переводить у чат, а Esc виводить із нього, P відкриває торбинку, K вікно «Кухня й табір», Esc закриває вікно. У дереві умінь: + і − змінюють масштаб, стрілки рухають, 0 вміщує все. Окремі літери й цифри можна вимкнути в Налаштуваннях.', '<strong>Keys:</strong> in a fight A attack or advance, R fall back, S skills (then 1-9 and 0), I items, D defend, B belt medicine, M belt mana potion, W skip the turn. Anywhere: 1 to 7 open the screens of the menu on the left, Enter goes to the chat and Esc out of it, P opens the pouch, K the Cooking & camp window, Esc closes a window. In the skill tree: + and − zoom, arrows move, 0 fits. Settings can switch the single letters and numbers off.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0340 migration'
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

-- Error codes (2)
with t(k, uk, src) as (values
  ('e_show_only_yours', 'Показати можна лише те, що належить тобі', 'You can only show what is yours'),
  ('e_chat_line_gone', 'Цього рядка вже немає', 'That line is gone')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, '0340 migration'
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
