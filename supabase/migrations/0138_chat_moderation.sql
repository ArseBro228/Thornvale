-- v0.20.1: chat moderation and realtime Broadcast.
--
-- 1. Moderation. Admins can warn, mute (all player chat) and ban (no play at all) a hero, for a time
--    or for good, delete single chat lines, clear a hero's recent lines, keep a word filter and set
--    slow mode / a minimum level for Global. Players can report a chat line; reports wait in a queue
--    in the admin panel's Moderation tab. Every action also goes to admin_actions (History tab).
-- 2. Realtime. Chat lines (Global, System, Guild, Party, Admin) and the world boss (HP and the damage
--    board) were sent with "postgres changes", which makes the Realtime server decode every change and
--    check it against each listener's row rules. Now triggers send them as Broadcast messages
--    (realtime.send) on private topics, and the tables leave the supabase_realtime publication.
--    Who may listen to which topic is decided once per join by a policy on realtime.messages.
--    Nobody but the database can send on these topics (no insert policy).
--
-- Re-runnable.

-- ------------------------------------------------------------------ tables
alter table public.characters add column if not exists muted_until timestamptz;
alter table public.characters add column if not exists banned_until timestamptz;

create table if not exists public.chat_sanctions (
  id           bigint generated always as identity primary key,
  character_id uuid not null references public.characters(id) on delete cascade,
  kind         text not null check (kind in ('warn', 'mute', 'ban')),
  reason       text not null default '',
  until        timestamptz,              -- null for a warning; 'infinity' = for good
  created_by   text not null,
  created_at   timestamptz not null default now(),
  lifted_at    timestamptz,
  lifted_by    text,
  seen_at      timestamptz               -- when the hero saw the warning / mute notice
);
create index if not exists chat_sanctions_char on public.chat_sanctions (character_id, id desc);

create table if not exists public.chat_reports (
  id          bigint generated always as identity primary key,
  reporter    uuid not null references public.characters(id) on delete cascade,
  target      uuid references public.characters(id) on delete cascade,
  channel     text not null check (channel in ('global', 'guild', 'party')),
  message_id  bigint not null,
  author      text not null,
  body        text not null,
  said_at     timestamptz not null,
  reason      text not null,
  created_at  timestamptz not null default now(),
  status      text not null default 'open' check (status in ('open', 'done', 'dismissed')),
  handled_by  text,
  handled_at  timestamptz,
  unique (reporter, channel, message_id)
);
create index if not exists chat_reports_open on public.chat_reports (status, id desc);
create index if not exists chat_reports_target on public.chat_reports (target);

create table if not exists public.chat_filter (
  word     text primary key,
  added_by text not null,
  added_at timestamptz not null default now()
);

create table if not exists public.chat_config (
  id               int primary key default 1 check (id = 1),
  global_cooldown  int not null default 2,   -- seconds between two Global lines (slow mode)
  global_min_level int not null default 1    -- level needed to talk in Global
);
insert into public.chat_config (id) values (1) on conflict do nothing;

alter table public.chat_sanctions enable row level security;
alter table public.chat_reports enable row level security;
alter table public.chat_filter enable row level security;
alter table public.chat_config enable row level security;
-- No policies: only the functions below read or write these.

-- ------------------------------------------------------------------ Broadcast helper
-- Sends one Broadcast message on a private topic; listeners get {d: p_payload}. Does nothing where Realtime is not installed
-- (the test database) and never lets a failed broadcast undo the game action that caused it.
create or replace function public.rt_send(p_topic text, p_event text, p_payload jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if to_regprocedure('realtime.send(jsonb,text,text,boolean)') is null then return; end if;
  -- Wrapped in {d: ...}: realtime.send adds its own "id" to a payload that has none.
  execute 'select realtime.send($1, $2, $3, true)' using jsonb_build_object('d', p_payload), p_event, p_topic;
exception when others then
  null;
end $$;
revoke execute on function public.rt_send(text, text, jsonb) from public, anon, authenticated;

-- Who may listen to a topic:
--   tv:world            everyone signed in (Global + System chat, world boss)
--   tv:guild:<uuid>     members of that guild
--   tv:party:<id>       members of that party
--   tv:admin            admins
--   tv:me:<hero uuid>   that hero's player (moderation notices)
create or replace function public.rt_can_listen(p_topic text) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); rest text;
begin
  if uid is null or p_topic is null then return false; end if;
  if p_topic = 'tv:world' then return true; end if;
  if p_topic = 'tv:admin' then return public.is_admin(); end if;
  if p_topic like 'tv:guild:%' then
    rest := substr(p_topic, 10);
    return exists (select 1 from public.guild_members m join public.characters c on c.id = m.character_id
                    where c.user_id = uid and m.guild_id::text = rest);
  end if;
  if p_topic like 'tv:party:%' then
    rest := substr(p_topic, 10);
    return exists (select 1 from public.party_members m join public.characters c on c.id = m.character_id
                    where c.user_id = uid and m.party_id::text = rest);
  end if;
  if p_topic like 'tv:me:%' then
    rest := substr(p_topic, 7);
    return exists (select 1 from public.characters c where c.user_id = uid and c.id::text = rest);
  end if;
  return false;
end $$;
revoke execute on function public.rt_can_listen(text) from public, anon;
grant execute on function public.rt_can_listen(text) to authenticated;

do $$
begin
  if to_regclass('realtime.messages') is not null then
    execute 'drop policy if exists "tv listen" on realtime.messages';
    execute $p$create policy "tv listen" on realtime.messages for select to authenticated
      using (realtime.messages.extension = 'broadcast' and public.rt_can_listen(realtime.topic()))$p$;
  end if;
end $$;

-- ------------------------------------------------------------------ triggers that broadcast
create or replace function public.rt_chat_row() returns trigger
language plpgsql security definer set search_path = public as $$
declare msg jsonb := jsonb_build_object('id', new.id, 'author', new.author, 'kind', new.kind, 'body', new.body,
                                        'created_at', new.created_at, 'character_id', new.character_id);
begin
  if tg_table_name = 'chat_messages' then
    perform public.rt_send('tv:world', 'chat', msg);
  elsif tg_table_name = 'guild_chat' then
    perform public.rt_send('tv:guild:' || new.guild_id, 'chat', msg);
  elsif tg_table_name = 'party_chat' then
    perform public.rt_send('tv:party:' || new.party_id, 'chat', msg);
  elsif tg_table_name = 'admin_chat' then
    perform public.rt_send('tv:admin', 'chat', msg);
  end if;
  return null;
end $$;

drop trigger if exists rt_chat on public.chat_messages;
create trigger rt_chat after insert on public.chat_messages for each row execute function public.rt_chat_row();
drop trigger if exists rt_chat on public.guild_chat;
create trigger rt_chat after insert on public.guild_chat for each row execute function public.rt_chat_row();
drop trigger if exists rt_chat on public.party_chat;
create trigger rt_chat after insert on public.party_chat for each row execute function public.rt_chat_row();
drop trigger if exists rt_chat on public.admin_chat;
create trigger rt_chat after insert on public.admin_chat for each row execute function public.rt_chat_row();

create or replace function public.rt_boss_row() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'world_boss' then
    -- Only what the boss panel shows; skip updates that change none of it.
    if tg_op = 'UPDATE' and (new.hp, new.max_hp, new.generation, new.name, new.level)
                            is not distinct from (old.hp, old.max_hp, old.generation, old.name, old.level) then
      return null;
    end if;
    perform public.rt_send('tv:world', 'boss', to_jsonb(new));
  else
    perform public.rt_send('tv:world', 'dmg', to_jsonb(new));
  end if;
  return null;
end $$;

drop trigger if exists rt_boss on public.world_boss;
create trigger rt_boss after update on public.world_boss for each row execute function public.rt_boss_row();
drop trigger if exists rt_boss on public.boss_damage;
create trigger rt_boss after insert or update on public.boss_damage for each row execute function public.rt_boss_row();

revoke execute on function public.rt_chat_row(), public.rt_boss_row() from public, anon, authenticated;

-- The chat and boss tables no longer go through postgres changes (settlements and sieges still do).
do $$
declare t text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach t in array array['chat_messages', 'guild_chat', 'party_chat', 'admin_chat', 'world_boss', 'boss_damage'] loop
      if exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
        execute format('alter publication supabase_realtime drop table public.%I', t);
      end if;
    end loop;
  end if;
end $$;

-- ------------------------------------------------------------------ bans keep heroes out
-- A banned hero is invisible to every game function (they all start from my_character()).
create or replace function public.my_character() returns public.characters
language sql stable security definer set search_path = public as $$
  select * from public.characters
   where user_id = auth.uid() and (banned_until is null or banned_until <= now())
$$;

-- sync() is what the client asks first, so it says why.
create or replace function public.chat_ban_check() returns void
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; why text;
begin
  select * into c from public.characters where user_id = auth.uid();
  if c.id is null or c.banned_until is null or c.banned_until <= now() then return; end if;
  select reason into why from public.chat_sanctions
   where character_id = c.id and kind = 'ban' and lifted_at is null order by id desc limit 1;
  if c.banned_until = 'infinity' then
    raise exception 'This hero is banned for good. Reason: %', coalesce(nullif(why, ''), '-')
      using detail = public.err_ev('e_banned_forever', jsonb_build_array(coalesce(nullif(why, ''), '-')));
  end if;
  raise exception 'This hero is banned until % (UTC). Reason: %', to_char(c.banned_until at time zone 'utc', 'YYYY-MM-DD HH24:MI'), coalesce(nullif(why, ''), '-')
    using detail = public.err_ev('e_banned_until', jsonb_build_array(to_char(c.banned_until at time zone 'utc', 'YYYY-MM-DD HH24:MI'), coalesce(nullif(why, ''), '-')));
end $$;
revoke execute on function public.chat_ban_check() from public, anon, authenticated;

do $$
declare src text := pg_get_functiondef('public.sync()'::regprocedure);
begin
  if position('chat_ban_check' in src) = 0 then
    src := replace(src, E'begin\n      if cid is not null then', E'begin\n      perform public.chat_ban_check();  /* v0201 bans */\n      if cid is not null then');
    if position('chat_ban_check' in src) = 0 then raise exception 'sync() patch point not found'; end if;
    execute src;
  end if;
end $$;

-- ------------------------------------------------------------------ chat gate
-- Masks filtered words with asterisks (whole words, any case).
create or replace function public.chat_clean(p_body text) returns text
language plpgsql stable security definer set search_path = public as $$
declare w text; b text := p_body;
begin
  for w in select word from public.chat_filter loop
    b := regexp_replace(b, '\m' || regexp_replace(w, '([.*+?^${}()|\[\]\\])', '\\\1', 'g') || '\M',
                        repeat('*', char_length(w)), 'gi');
  end loop;
  return b;
end $$;

-- Rules every player chat line passes (Global, Guild, Party): mutes, and for Global the slow mode
-- and minimum level.
create or replace function public.chat_gate(c public.characters, p_channel text) returns void
language plpgsql stable security definer set search_path = public as $$
declare cfg public.chat_config; why text; wait int;
begin
  if c.muted_until is not null and c.muted_until > now() then
    select reason into why from public.chat_sanctions
     where character_id = c.id and kind = 'mute' and lifted_at is null order by id desc limit 1;
    if c.muted_until = 'infinity' then
      raise exception 'You are muted. Reason: %', coalesce(nullif(why, ''), '-')
        using detail = public.err_ev('e_muted_forever', jsonb_build_array(coalesce(nullif(why, ''), '-')));
    end if;
    raise exception 'You are muted for % more min. Reason: %', ceil(extract(epoch from c.muted_until - now()) / 60)::int, coalesce(nullif(why, ''), '-')
      using detail = public.err_ev('e_muted_for_min', jsonb_build_array(ceil(extract(epoch from c.muted_until - now()) / 60)::int, coalesce(nullif(why, ''), '-')));
  end if;
  if p_channel = 'global' and not public.is_admin() then
    select * into cfg from public.chat_config where id = 1;
    if c.level < coalesce(cfg.global_min_level, 1) then
      raise exception 'Global chat opens at level %', cfg.global_min_level
        using detail = public.err_ev('e_global_chat_level', jsonb_build_array(cfg.global_min_level));
    end if;
    if coalesce(cfg.global_cooldown, 2) > 2 and c.last_chat_at is not null
       and now() - c.last_chat_at < make_interval(secs => cfg.global_cooldown) then
      wait := ceil(extract(epoch from c.last_chat_at + make_interval(secs => cfg.global_cooldown) - now()))::int;
      raise exception 'Slow mode: wait % s', wait using detail = public.err_ev('e_slow_mode_wait', jsonb_build_array(wait));
    end if;
  end if;
end $$;
revoke execute on function public.chat_gate(public.characters, text), public.chat_clean(text) from public, anon, authenticated;

create or replace function public.send_chat(p_body text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; b text := btrim(p_body);
begin
  c := public.my_character();
  if c.id is null then raise exception 'Create a hero to chat' using detail = public.err_ev('e_create_hero_chat', '[]'::jsonb); end if;
  if b = '' or char_length(b) > 280 then raise exception 'Messages are 1-280 characters' using detail = public.err_ev('e_messages_are_1_280', '[]'::jsonb); end if;
  perform public.chat_gate(c, 'global');
  if c.last_chat_at is not null and now() - c.last_chat_at < interval '2 seconds' then
    raise exception 'Slow down a little' using detail = public.err_ev('e_slow_down_little', '[]'::jsonb);
  end if;
  update public.characters set last_chat_at = now() where id = c.id;
  insert into public.chat_messages (character_id, author, body) values (c.id, c.name, public.chat_clean(b));
  delete from public.chat_messages where id < (select max(id) - 500 from public.chat_messages);
end $$;

create or replace function public.guild_say(p_body text) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('member'); c public.characters; b text := btrim(coalesce(p_body, ''));
begin
  select * into c from public.characters where id = m.character_id;
  if b = '' then return; end if;
  perform public.chat_gate(c, 'guild');
  if c.last_chat_at is not null and now() - c.last_chat_at < interval '2 seconds' then
    raise exception 'Slow down a little' using detail = public.err_ev('e_slow_down_little', '[]'::jsonb);
  end if;
  update public.characters set last_chat_at = now() where id = c.id;
  insert into public.guild_chat (guild_id, character_id, author, body) values (m.guild_id, c.id, c.name, public.chat_clean(left(b, 280)));
  delete from public.guild_chat where guild_id = m.guild_id and kind is distinct from 'system'
     and id < (select max(id) - 300 from public.guild_chat where guild_id = m.guild_id and kind is distinct from 'system');
end $$;

create or replace function public.party_say(p_body text) returns void
language plpgsql security definer set search_path = public as $$
declare
  c public.characters;
  pid bigint;
  b text := trim(coalesce(p_body, ''));
begin
  c := public.my_character();
  if c.id is null then raise exception 'Create a hero to chat' using detail = public.err_ev('e_create_hero_chat', '[]'::jsonb); end if;
  select party_id into pid from public.party_members where character_id = c.id;
  if pid is null then raise exception 'You are not in a party' using detail = public.err_ev('e_are_not_in_party', '[]'::jsonb); end if;
  if b = '' then raise exception 'Say something' using detail = public.err_ev('e_say_something', '[]'::jsonb); end if;
  perform public.chat_gate(c, 'party');
  if c.last_chat_at is not null and now() - c.last_chat_at < interval '1 second' then
    raise exception 'Slow down a little' using detail = public.err_ev('e_slow_down_little', '[]'::jsonb);
  end if;
  update public.characters set last_chat_at = now() where id = c.id;
  insert into public.party_chat (party_id, character_id, author, body) values (pid, c.id, c.name, public.chat_clean(left(b, 280)));
  delete from public.party_chat where party_id = pid
     and id < (select max(id) - 200 from public.party_chat where party_id = pid);
end $$;

-- ------------------------------------------------------------------ players: status and reports
-- Your active mute and the notices (warnings, mutes, lifted bans) you have not seen yet.
create or replace function public.my_chat_status() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then return null; end if;
  return jsonb_build_object(
    'muted_until', case when c.muted_until > now() then c.muted_until end,
    'mute_reason', (select reason from public.chat_sanctions where character_id = c.id and kind = 'mute'
                     and lifted_at is null and c.muted_until > now() order by id desc limit 1),
    'notices', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'kind', s.kind, 'reason', s.reason,
                         'until', s.until, 'at', s.created_at) order by s.id)
                           from public.chat_sanctions s
                          where s.character_id = c.id and s.seen_at is null and s.kind in ('warn', 'mute')
                            and s.lifted_at is null and s.created_at > now() - interval '30 days'), '[]'::jsonb));
end $$;

create or replace function public.chat_notices_seen() returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  update public.chat_sanctions set seen_at = now() where character_id = c.id and seen_at is null;
end $$;

-- Reports a chat line you can see. The line is copied, so deleting it later keeps the evidence.
create or replace function public.report_chat(p_channel text, p_id bigint, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare
  c public.characters := public.my_character();
  r record;
  why text := left(btrim(coalesce(p_reason, '')), 200);
begin
  if c.id is null then raise exception 'Create a hero to chat' using detail = public.err_ev('e_create_hero_chat', '[]'::jsonb); end if;
  if why = '' then raise exception 'Say why you report it' using detail = public.err_ev('e_report_say_why', '[]'::jsonb); end if;
  if p_channel = 'global' then
    select m.character_id, m.author, m.body, m.created_at, m.kind into r from public.chat_messages m where m.id = p_id;
  elsif p_channel = 'guild' then
    select m.character_id, m.author, m.body, m.created_at, m.kind into r from public.guild_chat m
     where m.id = p_id and m.guild_id in (select guild_id from public.guild_members where character_id = c.id);
  elsif p_channel = 'party' then
    select m.character_id, m.author, m.body, m.created_at, m.kind into r from public.party_chat m
     where m.id = p_id and m.party_id = (select party_id from public.party_members where character_id = c.id);
  end if;
  if r.author is null or r.kind is distinct from 'player' or r.character_id is null then
    raise exception 'That message is gone' using detail = public.err_ev('e_report_message_gone', '[]'::jsonb);
  end if;
  if r.character_id = c.id then
    raise exception 'You can''t report yourself' using detail = public.err_ev('e_report_self', '[]'::jsonb);
  end if;
  if exists (select 1 from public.chat_reports where reporter = c.id and channel = p_channel and message_id = p_id) then
    raise exception 'You already reported that message' using detail = public.err_ev('e_report_already', '[]'::jsonb);
  end if;
  if (select count(*) from public.chat_reports where reporter = c.id and created_at > now() - interval '1 day') >= 20 then
    raise exception 'You can report 20 messages a day' using detail = public.err_ev('e_report_daily_limit', '[]'::jsonb);
  end if;
  insert into public.chat_reports (reporter, target, channel, message_id, author, body, said_at, reason)
  values (c.id, r.character_id, p_channel, p_id, r.author, r.body, r.created_at, why);
  insert into public.admin_chat (author, kind, body)
  values ('Moderation', 'system', left(format('%s reported %s (%s): "%s" Reason: %s', c.name, r.author, p_channel, r.body, why), 500));
end $$;

-- ------------------------------------------------------------------ admin tools
-- Sets muted_until / banned_until from the sanctions that are still in force.
create or replace function public.chat_sanction_sync(p_char uuid) returns void
language sql security definer set search_path = public as $$
  update public.characters c set
    muted_until = (select max(until) from public.chat_sanctions s where s.character_id = c.id and s.kind = 'mute' and s.lifted_at is null and s.until > now()),
    banned_until = (select max(until) from public.chat_sanctions s where s.character_id = c.id and s.kind = 'ban' and s.lifted_at is null and s.until > now())
  where c.id = p_char;
$$;

-- Deletes chat lines and tells every open chat to drop them.
create or replace function public.chat_drop(p_channel text, p_ids bigint[]) returns int
language plpgsql security definer set search_path = public as $$
declare g uuid; pid bigint; n int := 0;
begin
  if p_ids is null or cardinality(p_ids) = 0 then return 0; end if;
  if p_channel = 'global' then
    delete from public.chat_messages where id = any(p_ids);
    get diagnostics n = row_count;
    perform public.rt_send('tv:world', 'chat_del', jsonb_build_object('ids', to_jsonb(p_ids)));
  elsif p_channel = 'guild' then
    for g in select distinct guild_id from public.guild_chat where id = any(p_ids) loop
      perform public.rt_send('tv:guild:' || g, 'chat_del', jsonb_build_object('ids', to_jsonb(p_ids)));
    end loop;
    delete from public.guild_chat where id = any(p_ids);
    get diagnostics n = row_count;
  elsif p_channel = 'party' then
    for pid in select distinct party_id from public.party_chat where id = any(p_ids) loop
      perform public.rt_send('tv:party:' || pid, 'chat_del', jsonb_build_object('ids', to_jsonb(p_ids)));
    end loop;
    delete from public.party_chat where id = any(p_ids);
    get diagnostics n = row_count;
  end if;
  return n;
end $$;

-- Deletes a hero's lines from the last p_hours hours in Global, Guild and Party chat.
create or replace function public.chat_purge(p_char uuid, p_hours int) returns int
language plpgsql security definer set search_path = public as $$
declare since timestamptz := now() - make_interval(hours => greatest(1, least(coalesce(p_hours, 24), 720))); n int := 0;
begin
  n := n + public.chat_drop('global', array(select id from public.chat_messages where character_id = p_char and kind = 'player' and created_at >= since));
  n := n + public.chat_drop('guild', array(select id from public.guild_chat where character_id = p_char and kind = 'player' and created_at >= since));
  n := n + public.chat_drop('party', array(select id from public.party_chat where character_id = p_char and kind = 'player' and created_at >= since));
  return n;
end $$;
revoke execute on function public.chat_sanction_sync(uuid), public.chat_drop(text, bigint[]), public.chat_purge(uuid, int) from public, anon, authenticated;

-- Warn, mute or ban. p_minutes null or 0 = for good (mute/ban). p_purge also deletes their lines from
-- the last 24 hours.
create or replace function public.admin_mod_sanction(p_char uuid, p_kind text, p_minutes int, p_reason text, p_purge boolean default false)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  who text := public.admin_check();
  c public.characters := public.admin_target(p_char);
  why text := left(btrim(coalesce(p_reason, '')), 300);
  till timestamptz;
  sid bigint;
  gone int := 0;
begin
  if p_kind not in ('warn', 'mute', 'ban') then
    raise exception 'Unknown action %', p_kind using detail = public.err_ev('e_mod_unknown_action', jsonb_build_array(p_kind));
  end if;
  if p_kind <> 'mute' and why = '' then
    raise exception 'Write a reason (the player sees it)' using detail = public.err_ev('e_mod_reason_needed', '[]'::jsonb);
  end if;
  if exists (select 1 from public.admins where user_id = c.user_id) and p_kind <> 'warn' then
    raise exception 'Admins can''t be muted or banned' using detail = public.err_ev('e_mod_admin_target', '[]'::jsonb);
  end if;
  if p_kind <> 'warn' then
    till := case when coalesce(p_minutes, 0) <= 0 then 'infinity'::timestamptz
                 else now() + make_interval(mins => least(p_minutes, 525600 * 10)) end;
  end if;
  insert into public.chat_sanctions (character_id, kind, reason, until, created_by)
  values (c.id, p_kind, why, till, who) returning id into sid;
  perform public.chat_sanction_sync(c.id);
  if coalesce(p_purge, false) then gone := public.chat_purge(c.id, 24); end if;
  perform public.rt_send('tv:me:' || c.id, 'sanction', jsonb_build_object('kind', p_kind, 'reason', why, 'until', till));
  perform public.admin_note(who, c, 'chat_' || p_kind,
    format('%s%s%s', case when till is null then '' when till = 'infinity' then 'for good' else 'until ' || to_char(till at time zone 'utc', 'YYYY-MM-DD HH24:MI') || ' UTC' end,
           case when why <> '' then ': ' || why else '' end,
           case when gone > 0 then format(' (%s lines deleted)', gone) else '' end));
  return sid;
end $$;

create or replace function public.admin_mod_lift(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); s public.chat_sanctions; c public.characters;
begin
  select * into s from public.chat_sanctions where id = p_id;
  if s.id is null or s.lifted_at is not null then
    raise exception 'Nothing to lift' using detail = public.err_ev('e_mod_nothing_lift', '[]'::jsonb);
  end if;
  update public.chat_sanctions set lifted_at = now(), lifted_by = who where id = p_id;
  perform public.chat_sanction_sync(s.character_id);
  select * into c from public.characters where id = s.character_id;
  perform public.rt_send('tv:me:' || c.id, 'sanction', jsonb_build_object('kind', 'lift', 'what', s.kind));
  perform public.admin_note(who, c, 'chat_lift', format('lifted %s #%s', s.kind, s.id));
end $$;

create or replace function public.admin_mod_delete(p_channel text, p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); r record; c public.characters;
begin
  if p_channel = 'global' then select character_id, author, body into r from public.chat_messages where id = p_id;
  elsif p_channel = 'guild' then select character_id, author, body into r from public.guild_chat where id = p_id;
  elsif p_channel = 'party' then select character_id, author, body into r from public.party_chat where id = p_id;
  end if;
  if r.author is null then raise exception 'That message is gone' using detail = public.err_ev('e_report_message_gone', '[]'::jsonb); end if;
  perform public.chat_drop(p_channel, array[p_id]);
  select * into c from public.characters where id = r.character_id;
  perform public.admin_note(who, c, 'chat_delete', format('%s: %s', p_channel, r.body));
end $$;

create or replace function public.admin_mod_purge(p_char uuid, p_hours int) returns int
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char); n int;
begin
  n := public.chat_purge(c.id, p_hours);
  perform public.admin_note(who, c, 'chat_purge', format('%s lines from the last %s h', n, p_hours));
  return n;
end $$;

-- Reports (open first), with how often the author was reported and what is on them now.
create or replace function public.admin_mod_reports(p_status text default 'open') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_check();
  return coalesce((select jsonb_agg(x order by x.id desc) from (
    select r.id, r.channel, r.message_id, r.author, r.body, r.said_at, r.reason, r.created_at, r.status,
           r.handled_by, r.handled_at, r.target,
           (select name from public.characters where id = r.reporter) as reporter,
           (select count(*) from public.chat_reports r2 where r2.target = r.target) as target_reports,
           (select count(*) from public.chat_reports r2 where r2.channel = r.channel and r2.message_id = r.message_id) as same_line,
           t.muted_until, t.banned_until
      from public.chat_reports r left join public.characters t on t.id = r.target
     where (p_status = 'all' or r.status = p_status)
     order by r.id desc limit 200) x), '[]'::jsonb);
end $$;

-- Closes a report and every other open report on the same line.
create or replace function public.admin_mod_report_close(p_id bigint, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); r public.chat_reports; c public.characters;
begin
  if p_status not in ('done', 'dismissed', 'open') then
    raise exception 'Unknown action %', p_status using detail = public.err_ev('e_mod_unknown_action', jsonb_build_array(p_status));
  end if;
  select * into r from public.chat_reports where id = p_id;
  if r.id is null then raise exception 'No such report' using detail = public.err_ev('e_mod_no_report', '[]'::jsonb); end if;
  update public.chat_reports set status = p_status, handled_by = case when p_status = 'open' then null else who end,
         handled_at = case when p_status = 'open' then null else now() end
   where channel = r.channel and message_id = r.message_id and (status = 'open' or id = p_id);
  select * into c from public.characters where id = r.target;
  perform public.admin_note(who, c, 'report_' || p_status, format('report #%s: %s', r.id, r.body));
end $$;

-- Everything the Moderation tab shows on its first page.
create or replace function public.admin_mod_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_check();
  return jsonb_build_object(
    'open_reports', (select count(*) from public.chat_reports where status = 'open'),
    'active', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'character_id', s.character_id, 'name', c.name,
                  'kind', s.kind, 'reason', s.reason, 'until', s.until, 'by', s.created_by, 'at', s.created_at) order by s.id desc)
                from public.chat_sanctions s join public.characters c on c.id = s.character_id
               where s.kind in ('mute', 'ban') and s.lifted_at is null and s.until > now()), '[]'::jsonb),
    'filter', coalesce((select jsonb_agg(word order by word) from public.chat_filter), '[]'::jsonb),
    'config', (select to_jsonb(x) - 'id' from public.chat_config x where id = 1));
end $$;

-- One hero: sanctions so far, reports against them and their recent lines in every channel.
create or replace function public.admin_mod_hero(p_char uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters;
begin
  perform public.admin_check();
  c := public.admin_target(p_char);
  return jsonb_build_object(
    'id', c.id, 'name', c.name, 'level', c.level, 'muted_until', c.muted_until, 'banned_until', c.banned_until,
    'is_admin', exists (select 1 from public.admins where user_id = c.user_id),
    'sanctions', coalesce((select jsonb_agg(to_jsonb(s) - 'character_id' order by s.id desc)
                             from public.chat_sanctions s where s.character_id = c.id), '[]'::jsonb),
    'reports', (select count(*) from public.chat_reports where target = c.id),
    'lines', coalesce((select jsonb_agg(x order by x.created_at desc) from (
        (select 'global' as channel, id, body, created_at from public.chat_messages where character_id = c.id and kind = 'player' order by id desc limit 40)
        union all
        (select 'guild', id, body, created_at from public.guild_chat where character_id = c.id and kind = 'player' order by id desc limit 40)
        union all
        (select 'party', id, body, created_at from public.party_chat where character_id = c.id and kind = 'player' order by id desc limit 40)
      ) x), '[]'::jsonb));
end $$;

create or replace function public.admin_mod_filter(p_word text, p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); w text := lower(btrim(coalesce(p_word, '')));
begin
  if w = '' or char_length(w) > 40 then
    raise exception 'Words are 1-40 characters' using detail = public.err_ev('e_mod_word_length', '[]'::jsonb);
  end if;
  if p_on then insert into public.chat_filter (word, added_by) values (w, who) on conflict do nothing;
  else delete from public.chat_filter where word = w; end if;
  perform public.admin_note_world(who, 'chat filter', case when p_on then 'filter_add' else 'filter_remove' end, w);
end $$;

create or replace function public.admin_mod_config(p_cooldown int, p_min_level int) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check();
begin
  update public.chat_config set global_cooldown = greatest(2, least(coalesce(p_cooldown, 2), 600)),
                                global_min_level = greatest(1, least(coalesce(p_min_level, 1), 100))
   where id = 1;
  perform public.admin_note_world(who, 'chat', 'chat_config', format('Global slow mode %s s, level %s+', p_cooldown, p_min_level));
end $$;

-- ------------------------------------------------------------------ grants
revoke execute on function public.my_chat_status(), public.chat_notices_seen(), public.report_chat(text, bigint, text),
  public.admin_mod_sanction(uuid, text, int, text, boolean), public.admin_mod_lift(bigint), public.admin_mod_delete(text, bigint),
  public.admin_mod_purge(uuid, int), public.admin_mod_reports(text), public.admin_mod_report_close(bigint, text),
  public.admin_mod_overview(), public.admin_mod_hero(uuid), public.admin_mod_filter(text, boolean), public.admin_mod_config(int, int)
  from public, anon;
grant execute on function public.my_chat_status(), public.chat_notices_seen(), public.report_chat(text, bigint, text),
  public.admin_mod_sanction(uuid, text, int, text, boolean), public.admin_mod_lift(bigint), public.admin_mod_delete(text, bigint),
  public.admin_mod_purge(uuid, int), public.admin_mod_reports(text), public.admin_mod_report_close(bigint, text),
  public.admin_mod_overview(), public.admin_mod_hero(uuid), public.admin_mod_filter(text, boolean), public.admin_mod_config(int, int)
  to authenticated;
