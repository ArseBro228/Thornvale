-- v0.31.6: Location chat, and test heroes that live on the server.
--
-- 1. LOCATION CHAT. A new chat channel heard only by the heroes who stand in the same place (zone). Lines live in
--    place_chat, travel over Realtime on the private topic tv:place:<zone>, and can be reported and moderated like
--    Global, Guild and Party lines.
-- 2. WHO IS ONLINE. online_now() names the heroes that live on the server (see 3); the client adds them to the
--    list of connected players.
-- 3. LIFE WITHOUT A BROWSER. Until now a test hero moved only while an admin's tab ran the lab's autopilot. Now an
--    admin tells heroes to "live" (lab_live_set) and a cron job (tv-lab-life, every minute) gives each of them a
--    turn every minute or few: the hero's own heartbeat (sync), answers to invitations, a fight by hand (turns
--    left alone are played on instinct by the game, as for any player) or Auto-Battle once the monster allows it,
--    a walk to a neighbouring place, and, rarely, a line of chat. Every action is still an ordinary player call
--    made as that hero (lab_try), so every rule of the game holds.
-- 4. PHRASES. The ten built-in lines are replaced by a table (lab_phrases, ~200 lines in English and Ukrainian
--    that admins can edit). Heroes speak much less often: a hero at most once in 25 minutes, all of them together
--    at most one line in 5 minutes in Global and one in 3 minutes per place (lab_switch, lab_live_config).
--    They use Location chat when a real player stands in the same place.
-- 5. Natural names for new test heroes (lab_spawn option "natural").
-- Safe to run again.

-- ===============================================================================================================
-- 1. Location chat
-- ===============================================================================================================
create table if not exists public.place_chat (
  id bigint generated always as identity primary key,
  zone text not null references public.zones (id) on delete cascade,
  character_id uuid references public.characters (id) on delete set null,
  author text not null,
  kind text not null default 'player' check (kind in ('player', 'system')),
  body text not null check (char_length(body) between 1 and 280),
  created_at timestamptz not null default now()
);
create index if not exists place_chat_zone on public.place_chat (zone, id);
create index if not exists place_chat_hero on public.place_chat (character_id);

-- The place the caller's hero stands in.
create or replace function public.my_zone() returns text
language plpgsql stable security definer set search_path = public as $$
begin
  return (select c.location from public.characters c where c.user_id = auth.uid());
end $$;
revoke all on function public.my_zone() from public, anon;
grant execute on function public.my_zone() to authenticated;

alter table public.place_chat enable row level security;
drop policy if exists "heroes read the chat of their place" on public.place_chat;
create policy "heroes read the chat of their place" on public.place_chat
  for select to authenticated using (zone = (select public.my_zone()));
revoke all on public.place_chat from public, anon, authenticated;
grant select on public.place_chat to authenticated;

create or replace function public.place_say(p_body text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; b text := btrim(coalesce(p_body, ''));
begin
  c := public.my_character();
  if c.id is null then raise exception 'Create a hero to chat' using detail = public.err_ev('e_create_hero_chat', '[]'::jsonb); end if;
  if b = '' or char_length(b) > 280 then raise exception 'Messages are 1-280 characters' using detail = public.err_ev('e_messages_are_1_280', '[]'::jsonb); end if;
  perform public.chat_gate(c, 'place');
  if c.last_chat_at is not null and now() - c.last_chat_at < interval '2 seconds' then
    raise exception 'Slow down a little' using detail = public.err_ev('e_slow_down_little', '[]'::jsonb);
  end if;
  update public.characters set last_chat_at = now() where id = c.id;
  insert into public.place_chat (zone, character_id, author, body) values (c.location, c.id, c.name, public.chat_clean(b));
  -- a place keeps its last 200 lines, and nothing older than a day
  delete from public.place_chat where zone = c.location
     and (id < (select max(id) - 200 from public.place_chat where zone = c.location) or created_at < now() - interval '1 day');
end $$;
revoke all on function public.place_say(text) from public, anon;
grant execute on function public.place_say(text) to authenticated;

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
  elsif tg_table_name = 'place_chat' then
    perform public.rt_send('tv:place:' || new.zone, 'chat', msg);
  elsif tg_table_name = 'admin_chat' then
    perform public.rt_send('tv:admin', 'chat', msg);
  end if;
  return null;
end $$;
drop trigger if exists rt_chat on public.place_chat;
create trigger rt_chat after insert on public.place_chat for each row execute function public.rt_chat_row();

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
  if p_topic like 'tv:place:%' then
    rest := substr(p_topic, 10);
    return exists (select 1 from public.characters c where c.user_id = uid and c.location = rest);
  end if;
  if p_topic like 'tv:me:%' then
    rest := substr(p_topic, 7);
    return exists (select 1 from public.characters c where c.user_id = uid and c.id::text = rest);
  end if;
  return false;
end $$;

-- ---- reports and moderation know the new channel ---------------------------------------------------------------
alter table public.chat_reports drop constraint if exists chat_reports_channel_check;
alter table public.chat_reports add constraint chat_reports_channel_check check (channel in ('global', 'guild', 'party', 'place'));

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
  elsif p_channel = 'place' then
    select m.character_id, m.author, m.body, m.created_at, m.kind into r from public.place_chat m
     where m.id = p_id and m.zone = c.location;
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

create or replace function public.chat_drop(p_channel text, p_ids bigint[]) returns integer
language plpgsql security definer set search_path = public as $$
declare g uuid; pid bigint; zn text; n int := 0;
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
  elsif p_channel = 'place' then
    for zn in select distinct zone from public.place_chat where id = any(p_ids) loop
      perform public.rt_send('tv:place:' || zn, 'chat_del', jsonb_build_object('ids', to_jsonb(p_ids)));
    end loop;
    delete from public.place_chat where id = any(p_ids);
    get diagnostics n = row_count;
  end if;
  return n;
end $$;

create or replace function public.chat_purge(p_char uuid, p_hours integer) returns integer
language plpgsql security definer set search_path = public as $$
declare since timestamptz := now() - make_interval(hours => greatest(1, least(coalesce(p_hours, 24), 720))); n int := 0;
begin
  n := n + public.chat_drop('global', array(select id from public.chat_messages where character_id = p_char and kind = 'player' and created_at >= since));
  n := n + public.chat_drop('guild', array(select id from public.guild_chat where character_id = p_char and kind = 'player' and created_at >= since));
  n := n + public.chat_drop('party', array(select id from public.party_chat where character_id = p_char and kind = 'player' and created_at >= since));
  n := n + public.chat_drop('place', array(select id from public.place_chat where character_id = p_char and kind = 'player' and created_at >= since));
  return n;
end $$;

create or replace function public.admin_mod_delete(p_channel text, p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); r record; c public.characters;
begin
  if p_channel = 'global' then select character_id, author, body into r from public.chat_messages where id = p_id;
  elsif p_channel = 'guild' then select character_id, author, body into r from public.guild_chat where id = p_id;
  elsif p_channel = 'party' then select character_id, author, body into r from public.party_chat where id = p_id;
  elsif p_channel = 'place' then select character_id, author, body into r from public.place_chat where id = p_id;
  end if;
  if r.author is null then raise exception 'That message is gone' using detail = public.err_ev('e_report_message_gone', '[]'::jsonb); end if;
  perform public.chat_drop(p_channel, array[p_id]);
  select * into c from public.characters where id = r.character_id;
  perform public.admin_note(who, c, 'chat_delete', format('%s: %s', p_channel, r.body));
end $$;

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
        union all
        (select 'place', id, body, created_at from public.place_chat where character_id = c.id and kind = 'player' order by id desc limit 40)
      ) x), '[]'::jsonb));
end $$;

-- ===============================================================================================================
-- 2. The lab's new columns and tables
-- ===============================================================================================================
alter table public.lab_bots add column if not exists live jsonb;               -- how the hero lives on the server; null = it does not
alter table public.lab_bots add column if not exists live_next timestamptz;    -- its next turn
alter table public.lab_bots add column if not exists live_at timestamptz;      -- its last turn
alter table public.lab_bots add column if not exists live_did text;            -- what it did then
alter table public.lab_bots add column if not exists lang text not null default 'en';   -- the language it speaks
alter table public.lab_bots add column if not exists said_at timestamptz;      -- its last line of chat
create index if not exists lab_bots_live on public.lab_bots (live_next) where live is not null;

alter table public.lab_switch add column if not exists live_batch int not null default 60;          -- turns per minute at most
alter table public.lab_switch add column if not exists chat_gap_global int not null default 300;    -- s between test heroes' lines in Global
alter table public.lab_switch add column if not exists chat_gap_place int not null default 180;     -- s between their lines in one place
alter table public.lab_switch add column if not exists chat_gap_hero int not null default 1500;     -- s between two lines of one hero
alter table public.lab_switch add column if not exists said_global_at timestamptz;
alter table public.lab_switch add column if not exists live_ran_at timestamptz;
alter table public.lab_switch add column if not exists live_note text;

create table if not exists public.lab_phrases (
  id bigint generated always as identity primary key,
  lang text not null default 'en',
  kind text not null default 'any' check (kind in ('any', 'wild', 'city')),         -- where it fits: anywhere, out in the wilds, in a city
  scope text not null default 'both' check (scope in ('both', 'place', 'global')),  -- Location chat, Global chat or both
  body text not null check (char_length(body) between 1 and 200),
  used_at timestamptz,
  unique (lang, body)
);
alter table public.lab_phrases enable row level security;
revoke all on public.lab_phrases from public, anon, authenticated;

-- ===============================================================================================================
-- 3. Who is online: the heroes that live on the server
-- ===============================================================================================================
create or replace function public.online_now() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(c.name order by c.name)
                     from public.lab_bots b join public.characters c on c.id = b.character_id
                    where b.live is not null and c.seen_at > now() - interval '6 minutes'), '[]'::jsonb);
end $$;
revoke all on function public.online_now() from public, anon;
grant execute on function public.online_now() to authenticated;
insert into public.play_rules (fn, kind) values ('online_now', 'read') on conflict (fn) do nothing;
select public.play_gucs_refresh();

-- ===============================================================================================================
-- 4. Chat lines of test heroes
-- ===============================================================================================================
-- One line from one hero, or nothing when it is too soon. Location chat when a real player stands in the same
-- place (seven times in ten), otherwise Global. p_free skips the waiting times (for chat load tests).
create or replace function public.lab_say(p_bot public.lab_bots, p_hero public.characters, p_free boolean default false) returns text
language plpgsql security definer set search_path = public as $$
declare sw public.lab_switch; z public.zones; chan text; ph public.lab_phrases; mon text; line text; e text; heard boolean;
begin
  select * into sw from public.lab_switch;
  if not p_free and p_bot.said_at is not null and p_bot.said_at > now() - make_interval(secs => sw.chat_gap_hero) then return null; end if;
  if p_hero.muted_until is not null and p_hero.muted_until > now() then return null; end if;
  select * into z from public.zones where id = p_hero.location;
  heard := exists (select 1 from public.characters o
                    where o.location = p_hero.location and o.id <> p_hero.id and o.seen_at > now() - public.nearby_window()
                      and not exists (select 1 from public.lab_bots b where b.character_id = o.id));
  chan := case when heard and public.rnd() < 0.7 then 'place' else 'global' end;
  if not p_free then
    if chan = 'place' and exists (select 1 from public.place_chat p join public.lab_bots b on b.character_id = p.character_id
                                   where p.zone = p_hero.location and p.created_at > now() - make_interval(secs => sw.chat_gap_place)) then
      return null;
    end if;
    if chan = 'global' and sw.said_global_at is not null and sw.said_global_at > now() - make_interval(secs => sw.chat_gap_global) then
      return null;
    end if;
  end if;
  select m.name into mon from public.monsters m where m.zone_id = p_hero.location and m.kind = 'normal' order by public.rnd() limit 1;
  -- one of the fifteen lines that waited longest, so that the whole list goes round before a line comes back
  select q.* into ph from (
    select p.* from public.lab_phrases p
     where p.lang = p_bot.lang and p.kind in ('any', case when z.city then 'city' else 'wild' end)
       and p.scope in ('both', chan) and (mon is not null or p.body not like '%{monster}%')
     order by p.used_at nulls first, p.id limit 15) q
   order by public.rnd() limit 1;
  if ph.id is null then
    select q.* into ph from (
      select p.* from public.lab_phrases p
       where p.lang = 'en' and p.kind = 'any' and p.scope in ('both', chan) and p.body not like '%{monster}%'
       order by p.used_at nulls first, p.id limit 15) q
     order by public.rnd() limit 1;
  end if;
  if ph.id is null then return null; end if;
  line := replace(replace(ph.body, '{place}', coalesce(z.name, 'here')), '{monster}', coalesce(mon, 'monster'));
  e := public.lab_try(p_bot.user_id, case when chan = 'place' then 'place_say' else 'send_chat' end, jsonb_build_object('p_body', line));
  if e is not null then return null; end if;
  update public.lab_phrases set used_at = clock_timestamp() where id = ph.id;
  update public.lab_bots set said_at = now() where character_id = p_bot.character_id;
  if chan = 'global' then update public.lab_switch set said_global_at = now(); end if;
  return case when chan = 'place' then 'said here: ' else 'said: ' end || line;
end $$;
revoke all on function public.lab_say(public.lab_bots, public.characters, boolean) from public, anon, authenticated;

create or replace function public.lab_phrases_list() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.lab_check();
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'lang', p.lang, 'kind', p.kind, 'scope', p.scope, 'body', p.body, 'used_at', p.used_at)
                                    order by p.lang, p.kind, p.id) from public.lab_phrases p), '[]'::jsonb);
end $$;
revoke all on function public.lab_phrases_list() from public, anon;
grant execute on function public.lab_phrases_list() to authenticated;

create or replace function public.lab_phrases_add(p_lang text, p_kind text, p_scope text, p_lines text[]) returns integer
language plpgsql security definer set search_path = public as $$
declare who text := public.lab_check(); n int := 0;
  lg text := lower(left(btrim(coalesce(p_lang, 'en')), 8));
  kd text := case when p_kind in ('any', 'wild', 'city') then p_kind else 'any' end;
  sc text := case when p_scope in ('both', 'place', 'global') then p_scope else 'both' end;
begin
  if lg = '' then lg := 'en'; end if;
  with ins as (
    insert into public.lab_phrases (lang, kind, scope, body)
    select distinct lg, kd, sc, left(btrim(x), 200) from unnest(coalesce(p_lines, '{}')) x where btrim(x) <> ''
    on conflict (lang, body) do nothing
    returning 1)
  select count(*) into n from ins;
  perform public.lab_note(who, 'lab_phrases', format('added %s chat lines (%s)', n, lg));
  return n;
end $$;
revoke all on function public.lab_phrases_add(text, text, text, text[]) from public, anon;
grant execute on function public.lab_phrases_add(text, text, text, text[]) to authenticated;

create or replace function public.lab_phrases_del(p_ids bigint[]) returns integer
language plpgsql security definer set search_path = public as $$
declare who text := public.lab_check(); n int := 0;
begin
  delete from public.lab_phrases where id = any (coalesce(p_ids, '{}'));
  get diagnostics n = row_count;
  perform public.lab_note(who, 'lab_phrases', format('removed %s chat lines', n));
  return n;
end $$;
revoke all on function public.lab_phrases_del(bigint[]) from public, anon;
grant execute on function public.lab_phrases_del(bigint[]) to authenticated;

-- ===============================================================================================================
-- 5. One autopilot step (the browser's and the server's): the old lab_step, split so that the server can use it
-- ===============================================================================================================
-- New in the mode: "duels": false leaves challenges unanswered; "chat" takes its lines from lab_phrases and keeps
-- the waiting times unless "chat_free" is true.
create or replace function public.lab_step_core(p_bots uuid[], p_mode jsonb) returns jsonb
language plpgsql security definer set search_path = public set statement_timeout = '55s' as $$
declare r record; res jsonb := '[]'::jsonb; did text[]; e text; x record; c public.characters; bt public.battles; sk text; f public.pvp_fights; idx int;
  style text := coalesce(p_mode ->> 'fight', ''); mon text; said text;
  ans boolean := coalesce((p_mode ->> 'answer')::boolean, false);
  acc boolean := coalesce((p_mode ->> 'duels')::boolean, coalesce((p_mode ->> 'answer')::boolean, false));
begin
  for r in select * from public.lab_pick(p_bots) loop
    did := '{}';
    if ans then
      for x in select party_id from public.party_invites where character_id = (r.hero).id loop
        e := public.lab_try((r.bot).user_id, 'party_accept', jsonb_build_object('p_party', x.party_id));
        did := did || coalesce('party: ' || e, 'joined a party');
      end loop;
      for x in select from_id from public.friend_requests where to_id = (r.hero).id loop
        e := public.lab_try((r.bot).user_id, 'friend_answer', jsonb_build_object('p_from', x.from_id, 'p_accept', true));
        did := did || coalesce('friend: ' || e, 'accepted a friend');
      end loop;
      for x in select guild_id from public.guild_invites where character_id = (r.hero).id loop
        e := public.lab_try((r.bot).user_id, 'guild_invite_answer', jsonb_build_object('p_guild', x.guild_id, 'p_accept', true));
        did := did || coalesce('guild: ' || e, 'joined a guild');
      end loop;
    end if;
    if acc then
      for x in select id from public.pvp_fights where status = 'pending' and target = (r.hero).id loop
        e := public.lab_try((r.bot).user_id, 'pvp_accept', jsonb_build_object('p_id', x.id));
        did := did || coalesce('duel: ' || e, 'accepted a duel');
      end loop;
    end if;
    if ans then
      for x in select id, b_joined, a_ok, b_ok, (a = (r.hero).id) as mine from public.trades where status = 'open' and (r.hero).id in (a, b) loop
        if not x.mine and not x.b_joined then
          e := public.lab_try((r.bot).user_id, 'trade_answer', jsonb_build_object('p_trade', x.id, 'p_yes', true));
          did := did || coalesce('trade: ' || e, 'opened the trade');
        elsif x.b_joined and ((x.mine and x.b_ok and not x.a_ok) or (not x.mine and x.a_ok and not x.b_ok)) then
          e := public.lab_try((r.bot).user_id, 'trade_accept', jsonb_build_object('p_trade', x.id));
          did := did || coalesce('trade: ' || e, 'accepted the trade');
        end if;
      end loop;
    end if;

    if coalesce((p_mode ->> 'duel')::boolean, false) then
      select * into f from public.pvp_fights p where p.status = 'active' and p.live and (r.hero).id = any (p.side_a || p.side_b) order by p.id desc limit 1;
      if f.id is not null then
        select (el.ord - 1)::int into idx from jsonb_array_elements(f.state -> 'f') with ordinality el(v, ord) where el.v ->> 'id' = (r.hero).id::text;
        if idx is not null and (f.state ->> 'actor')::int = idx and f.state -> 'f' -> idx ->> 'out' is null then
          e := public.lab_try((r.bot).user_id, 'pvp_act', jsonb_build_object('p_id', f.id, 'p_action', 'attack'));
          if e is null or e not like '%only just begun%' then did := did || coalesce('duel: ' || e, 'struck in the duel'); end if;
        end if;
      end if;
    end if;

    if coalesce((p_mode ->> 'siege')::boolean, false) then
      select * into x from public.sieges sg
       where sg.status = 'pending' and sg.starts_at <= now() and sg.breached_at is null
         and sg.region = (select z.region from public.zones z where z.id = (r.hero).location) limit 1;
      if x.id is not null then
        e := public.lab_try((r.bot).user_id, 'siege_strike', '{}'::jsonb);
        if e is null then
          did := did || (case when x.attacker = (select gm.guild_id from public.guild_members gm where gm.character_id = (r.hero).id)
                              then 'struck the walls' else 'mended the walls' end);
        elsif e not like 'Catch your breath%' and e not like 'Only the besieging%' and e not like 'There is no siege%' and e not like 'The walls are down%' then
          did := did || ('siege: ' || e);
        end if;
      end if;
    end if;

    select * into bt from public.battles where character_id = (r.hero).id and status = 'active' order by id desc limit 1;
    if style <> '' and bt.id is not null then
      e := 'x';
      if style = 'skills' then
        select k.skill_id into sk from public.character_skills k join public.skills s on s.id = k.skill_id
         where k.character_id = (r.hero).id and k.equipped and coalesce(s.kind, '') <> 'passive' order by public.rnd() limit 1;
        if sk is not null then
          e := public.lab_try((r.bot).user_id, 'fight_action', jsonb_build_object('p_action', 'skill:' || sk));
          if e is null then did := did || ('used ' || sk); end if;
        end if;
      end if;
      if e is not null then
        e := public.lab_try((r.bot).user_id, 'fight_action', jsonb_build_object('p_action', case when style = 'defend' then 'guard' else 'attack' end));
        if e is null then did := did || (case when style = 'defend' then 'defended' else 'attacked' end)::text;
        elsif e not like '%not your turn%' and e not like '%only just begun%' and e not like '%Wait%' then did := did || ('fight: ' || e); end if;
      end if;
    elsif coalesce((p_mode ->> 'hunt')::boolean, false) and bt.id is null then
      select * into c from public.characters where id = (r.hero).id;
      if c.action is null and public.current_hp(c.id) * 3 >= (select max_hp from public.char_stats(c.id)) then
        mon := coalesce(nullif(p_mode ->> 'monster', ''), (select m.id from public.monsters m where m.zone_id = c.location order by (m.kind = 'normal') desc, public.rnd() limit 1));
        if mon is not null then
          e := public.lab_try((r.bot).user_id, 'start_fight', jsonb_build_object('p_monster', mon));
          did := did || coalesce('hunt: ' || e, 'attacked ' || mon);
        end if;
      end if;
    end if;

    if coalesce((p_mode ->> 'chat')::numeric, 0) > 0 and public.rnd() < (p_mode ->> 'chat')::numeric then
      select * into c from public.characters where id = (r.hero).id;
      said := public.lab_say(r.bot, c, coalesce((p_mode ->> 'chat_free')::boolean, false));
      if said is not null then did := did || said; end if;
    end if;

    if array_length(did, 1) > 0 then
      res := res || jsonb_build_array(jsonb_build_object('id', (r.hero).id, 'name', (r.hero).name, 'did', to_jsonb(did)));
    end if;
  end loop;
  update public.characters set seen_at = now() where id in (select (y.hero).id from public.lab_pick(p_bots) y);
  return res;
end $$;
revoke all on function public.lab_step_core(uuid[], jsonb) from public, anon, authenticated;

create or replace function public.lab_step(p_bots uuid[], p_mode jsonb) returns jsonb
language plpgsql security definer set search_path = public set statement_timeout = '55s' as $$
begin
  perform public.lab_check();
  if coalesce(array_length(p_bots, 1), 0) > 100 then
    raise exception 'At most 100 heroes per order' using detail = public.err_ev('e_lab_too_many', '[]'::jsonb);
  end if;
  return public.lab_step_core(p_bots, p_mode);
end $$;
revoke all on function public.lab_step(uuid[], jsonb) from public, anon;
grant execute on function public.lab_step(uuid[], jsonb) to authenticated;

-- ===============================================================================================================
-- 6. Life on the server
-- ===============================================================================================================
-- One turn of one hero. Returns what it did (for the lab's list).
create or replace function public.lab_live_one(b public.lab_bots) returns text
language plpgsql security definer set search_path = public as $$
declare mode jsonb := coalesce(b.live, '{}'::jsonb); c public.characters; bt public.battles; z public.zones;
  did text[] := '{}'; e text; res jsonb; st text; roll numeric; chance numeric; said text;
  mon_id text; mon_name text; nx_id text; nx_name text; kills int; hurt boolean := false;
  hunt boolean := coalesce((mode ->> 'hunt')::boolean, false);
  wander boolean := coalesce((mode ->> 'wander')::boolean, false);
  ans boolean := coalesce((mode ->> 'answer')::boolean, false);
  duels boolean := coalesce((mode ->> 'duels')::boolean, false);
begin
  -- the hero's own heartbeat: roads end, Auto-Battle fights are counted, finished work is collected
  e := public.lab_try(b.user_id, 'sync', '{}'::jsonb);
  select * into c from public.characters where id = b.character_id;
  if c.id is null then return null; end if;
  update public.characters set seen_at = now() where id = c.id;
  if c.banned_until is not null and c.banned_until > now() then return 'banned'; end if;

  if ans or duels then
    res := public.lab_step_core(array[c.id], jsonb_build_object('answer', ans, 'duels', duels, 'duel', duels));
    if jsonb_array_length(res) > 0 then
      did := did || array(select jsonb_array_elements_text(res -> 0 -> 'did'));
    end if;
    select * into c from public.characters where id = c.id;
  end if;

  select * into bt from public.battles where character_id = c.id and status = 'active' order by id desc limit 1;
  if bt.id is not null then
    -- Turns left alone for half a minute were played on instinct by the game; this is the hero's own blow.
    e := public.lab_try(b.user_id, 'fight_action', jsonb_build_object('p_action', 'attack'));
    select status into st from public.battles where id = bt.id;
    did := did || (case coalesce(st, 'over') when 'active' then 'fighting ' when 'won' then 'won against ' when 'lost' then 'lost to '
                     when 'fled' then 'left the fight with ' else 'fought ' end || bt.monster_name);
  elsif c.action is not null then
    did := did || (case c.action when 'travel' then 'on the way to ' || coalesce((select name from public.zones where id = c.action_zone), 'a place')
                     when 'hunt' then 'Auto-Battle' else c.action end);
    if c.auto_monster is not null and wander and public.rnd() < 0.04 then
      e := public.lab_try(b.user_id, 'stop_auto', '{}'::jsonb);
      if e is null then did := did || 'stopped Auto-Battle'::text; end if;
    end if;
  elsif c.auto_monster is not null then
    did := did || ('Auto-Battle: ' || coalesce((select name from public.monsters where id = c.auto_monster), c.auto_monster));
    if wander and public.rnd() < 0.04 then
      e := public.lab_try(b.user_id, 'stop_auto', '{}'::jsonb);
      if e is null then did := did || 'stopped Auto-Battle'::text; end if;
    end if;
  else
    select * into z from public.zones where id = c.location;
    roll := public.rnd();
    hurt := public.current_hp(c.id) * 3 < (select max_hp from public.char_stats(c.id));
    if hunt and not hurt then
      select m.id, m.name into mon_id, mon_name from public.monsters m
       where m.zone_id = c.location and m.kind = 'normal' and m.level <= c.level + 1
       order by (m.level >= c.level - 3) desc, public.rnd() limit 1;
    end if;
    if wander and (roll < (case when coalesce(z.city, false) then 0.30 else 0.12 end) or (mon_id is null and roll < 0.55)) then
      select zz.id, zz.name into nx_id, nx_name
        from public.zone_paths p join public.zones zz on zz.id = case when p.a = c.location then p.b else p.a end
       where c.location in (p.a, p.b) and zz.dungeon is null and zz.min_level <= c.level
       order by public.rnd() limit 1;
      if nx_id is not null then
        e := public.lab_try(b.user_id, 'travel', jsonb_build_object('p_zone', nx_id));
        did := did || coalesce('road: ' || e, 'set out for ' || nx_name);
      end if;
    elsif mon_id is not null then
      select r.kills into kills from public.monster_records r where r.character_id = c.id and r.monster_id = mon_id;
      if coalesce(kills, 0) >= public.auto_unlock_kills(mon_id) then
        e := public.lab_try(b.user_id, 'start_auto', jsonb_build_object('p_monster', mon_id));
        did := did || coalesce('Auto-Battle: ' || e, 'started Auto-Battle on ' || mon_name);
      else
        e := public.lab_try(b.user_id, 'start_fight', jsonb_build_object('p_monster', mon_id));
        did := did || coalesce('hunt: ' || e, 'attacked ' || mon_name);
      end if;
    else
      did := did || (case when hurt then 'resting' else 'looking around' end)::text;
    end if;
  end if;

  chance := case mode ->> 'chat' when 'often' then 0.20 when 'some' then 0.08 when 'rare' then 0.03 else 0 end;
  if chance > 0 and public.rnd() < chance then
    select * into c from public.characters where id = c.id;
    said := public.lab_say(b, c, false);
    if said is not null then did := did || said; end if;
  end if;
  return nullif(array_to_string(did, '; '), '');
end $$;
revoke all on function public.lab_live_one(public.lab_bots) from public, anon, authenticated;

-- Turns for the heroes whose time has come (at most p_max of them). Cron calls it through lab_live_run().
create or replace function public.lab_live_tick(p_max integer default null) returns integer
language plpgsql security definer set search_path = public as $$
declare sw public.lab_switch; r public.lab_bots; n int := 0; did text; t0 timestamptz := clock_timestamp(); nxt timestamptz; c public.characters;
  sub text := current_setting('request.jwt.claim.sub', true); cl text := current_setting('request.jwt.claims', true);
begin
  if not public.lab_on() then return 0; end if;
  select * into sw from public.lab_switch;
  -- Called by cron there is no request at all: the heroes act as signed-in players.
  if coalesce(cl, '') = '' then perform set_config('request.jwt.claims', '{"role":"authenticated"}', true); end if;
  perform set_config('lab.quiet', '1', true);
  for r in select b.* from public.lab_bots b
            where b.live is not null and (b.live_next is null or b.live_next <= now())
            order by b.live_next nulls first
            limit greatest(1, least(coalesce(p_max, sw.live_batch), sw.live_batch))
            for update skip locked
  loop
    begin
      did := public.lab_live_one(r);
    exception when others then
      did := 'error: ' || sqlerrm;
    end;
    select * into c from public.characters where id = r.character_id;
    nxt := clock_timestamp() + case
      when exists (select 1 from public.battles f where f.character_id = c.id and f.status = 'active')
        then make_interval(secs => 40 + floor(public.rnd() * 30))
      when c.action is not null and c.action_ends_at is not null and c.auto_monster is null
        then greatest(make_interval(secs => 45), least(c.action_ends_at - clock_timestamp() + interval '5 seconds', interval '6 minutes'))
      when c.auto_monster is not null then make_interval(secs => 150 + floor(public.rnd() * 150))
      else make_interval(secs => 80 + floor(public.rnd() * 160)) end;
    update public.lab_bots set live_next = nxt, live_at = clock_timestamp(), live_did = left(coalesce(did, live_did), 300)
     where character_id = r.character_id;
    n := n + 1;
    exit when clock_timestamp() - t0 > interval '20 seconds';
  end loop;
  perform set_config('lab.quiet', '', true);
  perform public.lab_unwear(sub, cl);
  return n;
end $$;
revoke all on function public.lab_live_tick(integer) from public, anon, authenticated;

-- What cron runs every minute. Small batches, each saved before the next begins, so that no hero's row stays
-- locked for long and a real player who meets a test hero never waits for the whole round.
create or replace procedure public.lab_live_run()
language plpgsql as $$
declare n int; total int := 0; cap int; t0 timestamptz := clock_timestamp();
begin
  select s.live_batch into cap from public.lab_switch s where s.enabled;
  if cap is null then return; end if;
  if not exists (select 1 from public.lab_bots b where b.live is not null) then return; end if;
  -- they stay "here" for the heroes around them between their turns
  update public.characters c set seen_at = now()
   where c.id in (select b.character_id from public.lab_bots b where b.live is not null)
     and (c.seen_at is null or c.seen_at < now() - interval '2 minutes');
  commit;
  loop
    n := public.lab_live_tick(5);
    total := total + n;
    commit;
    exit when n = 0 or total >= cap or clock_timestamp() - t0 > interval '25 seconds';
  end loop;
  update public.lab_switch set live_ran_at = now(),
         live_note = format('%s turns in %s ms', total, round(extract(epoch from clock_timestamp() - t0) * 1000));
end $$;
revoke all on procedure public.lab_live_run() from public, anon, authenticated;

-- Start (a mode) or stop (null) the life of these heroes on the server.
--   {"hunt": true, "wander": true, "answer": true, "duels": false, "chat": "rare", "langs": ["en", "ua"]}
create or replace function public.lab_live_set(p_bots uuid[], p_mode jsonb) returns integer
language plpgsql security definer set search_path = public as $$
declare who text := public.lab_check(); n int := 0; m jsonb; langs text[] := '{}';
begin
  if p_mode is null or jsonb_typeof(p_mode) <> 'object' then
    update public.lab_bots set live = null, live_next = null where character_id = any (coalesce(p_bots, '{}')) and live is not null;
    get diagnostics n = row_count;
    perform public.lab_note(who, 'lab_live', format('%s test heroes stopped living on the server', n));
    return n;
  end if;
  m := jsonb_build_object(
    'hunt', coalesce((p_mode ->> 'hunt')::boolean, true), 'wander', coalesce((p_mode ->> 'wander')::boolean, true),
    'answer', coalesce((p_mode ->> 'answer')::boolean, true), 'duels', coalesce((p_mode ->> 'duels')::boolean, false),
    'chat', case when p_mode ->> 'chat' in ('off', 'rare', 'some', 'often') then p_mode ->> 'chat' else 'rare' end);
  if jsonb_typeof(p_mode -> 'langs') = 'array' then
    langs := array(select distinct x from jsonb_array_elements_text(p_mode -> 'langs') x
                    where exists (select 1 from public.lab_phrases p where p.lang = x));
  end if;
  update public.lab_bots b
     set live = m, live_next = now() + make_interval(secs => floor(public.rnd() * 60)),
         lang = case when cardinality(langs) > 0 then langs[least(cardinality(langs), 1 + floor(public.rnd() * cardinality(langs))::int)] else b.lang end
   where b.character_id = any (coalesce(p_bots, '{}'));
  get diagnostics n = row_count;
  perform public.lab_note(who, 'lab_live', format('%s test heroes live on the server (%s)', n, m::text));
  return n;
end $$;
revoke all on function public.lab_live_set(uuid[], jsonb) from public, anon;
grant execute on function public.lab_live_set(uuid[], jsonb) to authenticated;

-- A turn right now for these living heroes (an admin's "do not wait for the minute").
create or replace function public.lab_live_poke(p_bots uuid[]) returns integer
language plpgsql security definer set search_path = public set statement_timeout = '55s' as $$
begin
  perform public.lab_check();
  update public.lab_bots set live_next = now() where character_id = any (coalesce(p_bots, '{}')) and live is not null;
  return public.lab_live_tick(25);
end $$;
revoke all on function public.lab_live_poke(uuid[]) from public, anon;
grant execute on function public.lab_live_poke(uuid[]) to authenticated;

-- The pace: {"live_batch": 60, "chat_gap_global": 300, "chat_gap_place": 180, "chat_gap_hero": 1500}
create or replace function public.lab_live_config(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare who text := public.lab_check();
begin
  update public.lab_switch set
    live_batch = greatest(1, least(coalesce((p ->> 'live_batch')::int, live_batch), 300)),
    chat_gap_global = greatest(10, least(coalesce((p ->> 'chat_gap_global')::int, chat_gap_global), 86400)),
    chat_gap_place = greatest(10, least(coalesce((p ->> 'chat_gap_place')::int, chat_gap_place), 86400)),
    chat_gap_hero = greatest(10, least(coalesce((p ->> 'chat_gap_hero')::int, chat_gap_hero), 86400));
  perform public.lab_note(who, 'lab_live', format('pace: %s', p::text));
  return public.lab_info();
end $$;
revoke all on function public.lab_live_config(jsonb) from public, anon;
grant execute on function public.lab_live_config(jsonb) to authenticated;

create or replace function public.lab_info() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.characters; sw public.lab_switch;
begin
  if not public.is_admin() or not public.lab_on() then return jsonb_build_object('on', false); end if;
  select * into me from public.characters where user_id = auth.uid();
  select * into sw from public.lab_switch;
  return jsonb_build_object('on', true, 'release', public.lab_release(),
    'bots', (select count(*) from public.lab_bots), 'max_bots', sw.max_bots,
    'life', jsonb_build_object('living', (select count(*) from public.lab_bots where live is not null),
              'ran_at', sw.live_ran_at, 'note', sw.live_note, 'live_batch', sw.live_batch,
              'chat_gap_global', sw.chat_gap_global, 'chat_gap_place', sw.chat_gap_place, 'chat_gap_hero', sw.chat_gap_hero,
              'phrases', (select coalesce(jsonb_object_agg(q.lang, q.n), '{}'::jsonb) from (select lang, count(*) as n from public.lab_phrases group by lang) q)),
    'me', case when me.id is null then null else jsonb_build_object('id', me.id, 'name', me.name, 'location', me.location,
            'city_spot', me.city_spot, 'side', me.side, 'level', me.level,
            'guild', (select guild_id from public.guild_members where character_id = me.id)) end);
end $$;
revoke all on function public.lab_info() from public, anon;
grant execute on function public.lab_info() to authenticated;

create or replace function public.lab_list() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.lab_check();
  return coalesce((select jsonb_agg(x order by x.n) from (
    select c.id, c.name, b.n, b.squad, c.level, c.class, c.role, c.subclass, c.race, c.side, c.gold,
           c.location, z.name as location_name, c.city_spot, c.action, c.action_ends_at, c.auto_monster,
           c.hp, c.seen_at, b.last, b.live, b.live_at, b.live_did, b.lang,
           (select jsonb_build_object('id', f.id, 'monster', f.monster_name, 'hp', f.hero_hp, 'max_hp', f.hero_max_hp,
                     'm_hp', f.monster_hp, 'm_max', f.monster_max_hp, 'group', f.group_id)
              from public.battles f where f.character_id = c.id and f.status = 'active' order by f.id desc limit 1) as fight,
           (select jsonb_build_object('id', p.id, 'status', p.status, 'kind', p.kind)
              from public.pvp_fights p where p.status in ('pending', 'active') and (c.id = any (p.side_a || p.side_b) or p.target = c.id)
             order by p.id desc limit 1) as duel,
           (select jsonb_build_object('id', pm.party_id, 'leader', pm.party_id is not null and pa.leader_id = c.id,
                     'size', (select count(*) from public.party_members m2 where m2.party_id = pm.party_id))
              from public.party_members pm join public.parties pa on pa.id = pm.party_id where pm.character_id = c.id) as party,
           (select jsonb_build_object('id', g.id, 'tag', g.tag, 'name', g.name, 'rank', gm.rank)
              from public.guild_members gm join public.guilds g on g.id = gm.guild_id where gm.character_id = c.id) as guild,
           (select count(*) from public.party_invites i where i.character_id = c.id)
             + (select count(*) from public.friend_requests q where q.to_id = c.id)
             + (select count(*) from public.guild_invites gi where gi.character_id = c.id)
             + (select count(*) from public.trades t where t.status = 'open' and t.b = c.id and not t.b_joined)
             + (select count(*) from public.pvp_fights p where p.status = 'pending' and p.target = c.id) as waiting
      from public.lab_bots b
      join public.characters c on c.id = b.character_id
      left join public.zones z on z.id = c.location) x), '[]'::jsonb);
end $$;
revoke all on function public.lab_list() from public, anon;
grant execute on function public.lab_list() to authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'tv-lab-life';
    perform cron.schedule('tv-lab-life', '* * * * *', 'call public.lab_live_run()');
  end if;
exception when others then
  raise notice 'pg_cron not usable (%); test heroes will not live on the server here', sqlerrm;
end $$;

-- ===============================================================================================================
-- 7. Natural names for new test heroes: lab_spawn(n, {"natural": true})
-- ===============================================================================================================
create or replace function public.lab_name() returns text
language plpgsql security definer set search_path = public as $$
declare
  a text[] := array['Al','Bran','Cor','Dar','El','Fen','Gar','Hal','Is','Jor','Kael','Lir','Mor','Nar','Or','Per','Quin','Ros','Syl','Tor',
                    'Ul','Var','Wyn','Yor','Zan','Ael','Bel','Cal','Dor','Eld','Fal','Gwen','Hel','Il','Kor','Lor','Mel','Nor','Oth','Rhy',
                    'Sor','Tal','Vel','Wil','Ost','Rad','Myr','Bog','Yar','Tar','Lys','Dan','Ol','Tym','Zor','Mir','Sviat','Vol'];
  m text[] := array['a','e','i','o','an','en','in','or','ar','el','','','',''];
  z text[] := array['dric','wen','mir','las','dor','ric','na','ra','len','thas','gar','bert','lyn','mund','rin','vyn','da','ron','wyn','sa',
                    'tia','nor','rik','lan','mar','is','eth','ia','us','on','slav','ko','ka','yk','ana','as','ena','im','yn','ek'];
  p text[] := array['Dark','Wolf','Storm','Night','Iron','Red','Old','Mad','Lucky','Grim','Wild','Silent','Frost','Ash','Black','Grey',
                    'Swift','Lone','Brave','Sly','Kozak','Vovk','Sokil','Bury','Thorn','Ember','Moon','Stone'];
  q text[] := array['Blade','Fang','Hunter','Fox','Bear','Crow','Mage','Knight','Rider','Arrow','Hammer','Shade','Hawk','Raven','Wanderer',
                    'Smith','Bard','Monk','Viper','Owl','Lynx','Rogue','Ranger','Warden'];
  r numeric := public.rnd(); nm text;
begin
  if r < 0.62 then
    nm := a[least(cardinality(a), 1 + floor(public.rnd() * cardinality(a))::int)]
       || m[least(cardinality(m), 1 + floor(public.rnd() * cardinality(m))::int)]
       || z[least(cardinality(z), 1 + floor(public.rnd() * cardinality(z))::int)];
  else
    nm := p[least(cardinality(p), 1 + floor(public.rnd() * cardinality(p))::int)]
       || q[least(cardinality(q), 1 + floor(public.rnd() * cardinality(q))::int)];
  end if;
  if public.rnd() < 0.22 then nm := nm || (1 + floor(public.rnd() * 98))::int::text; end if;
  return left(nm, 16);
end $$;
revoke all on function public.lab_name() from public, anon, authenticated;

create or replace function public.lab_spawn(p_count integer, p_opts jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path = public set statement_timeout = '55s' as $$
declare who text := public.lab_check(); me public.characters; base text := coalesce(nullif(p_opts ->> 'name', ''), 'Bot');
  v_squad text := left(coalesce(p_opts ->> 'squad', ''), 24); st jsonb := coalesce(p_opts -> 'set', '{}'::jsonb);
  sub text := current_setting('request.jwt.claim.sub', true); cl text := current_setting('request.jwt.claims', true);
  have int; cap int; num int; nm text; uid uuid; cid uuid; res jsonb := '[]'::jsonb; notes jsonb; col text; made int := 0; v_off int := coalesce((p_opts ->> 'offset')::int, 0);
  v_natural boolean := coalesce((p_opts ->> 'natural')::boolean, false);
begin
  if p_count is null or p_count < 1 or p_count > 25 then
    raise exception 'Make 1 to 25 heroes at a time' using detail = public.err_ev('e_lab_spawn_count', '[]'::jsonb);
  end if;
  if base !~ '^[A-Za-z][A-Za-z0-9]{1,9}$' then
    raise exception 'The name must be 2 to 10 letters or numbers and start with a letter' using detail = public.err_ev('e_lab_name', '[]'::jsonb);
  end if;
  select count(*) into have from public.lab_bots;
  select max_bots into cap from public.lab_switch;
  if have + p_count > cap then
    raise exception 'That would be more than % test heroes. Remove some first.', cap using detail = public.err_ev('e_lab_full', jsonb_build_array(cap));
  end if;
  select * into me from public.characters where user_id = auth.uid();
  select coalesce(max(n), 0) into num from public.lab_bots;
  perform set_config('lab.quiet', '1', true);
  for k in 1 .. p_count loop
    loop
      num := num + 1;
      nm := case when v_natural then public.lab_name() else base || '_' || lpad(num::text, 3, '0') end;
      exit when not exists (select 1 from public.characters where lower(name) = lower(nm));
    end loop;
    uid := gen_random_uuid();
    insert into auth.users (id, instance_id, aud, role, email, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
    values (uid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', lower(nm) || '@bots.thornvale.invalid',
            '{"provider": "lab", "providers": ["lab"]}'::jsonb, '{"lab_bot": true}'::jsonb, now(), now());
    -- the auth service reads these as text and trips over NULL; which of them exist depends on its version
    for col in select column_name from information_schema.columns
                where table_schema = 'auth' and table_name = 'users' and data_type in ('text', 'character varying') and is_generated = 'NEVER'
                  and column_name in ('confirmation_token', 'recovery_token', 'email_change_token_new', 'email_change',
                                      'email_change_token_current', 'phone_change', 'phone_change_token', 'reauthentication_token', 'email_change_token')
    loop
      execute format('update auth.users set %I = '''' where id = $1 and %I is null', col, col) using uid;
    end loop;
    perform public.lab_wear(uid);
    cid := public.create_character(nm, null);
    perform public.lab_unwear(sub, cl);
    perform public.play_tidy();
    delete from public.chat_messages where kind = 'system' and body = format('%s has arrived in Thornvale.', nm);
    insert into public.lab_bots (character_id, user_id, n, squad, made_by) values (cid, uid, num, v_squad, who);
    made := made + 1;
    notes := public.lab_setup_one(cid, uid, case when st ? 'place' then st else st || jsonb_build_object('place', '$me') end, v_off + made, me);
    res := res || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('id', cid, 'name', nm,
      'ok', jsonb_array_length(notes) = 0, 'err', nullif(array_to_string(array(select jsonb_array_elements_text(notes)), '; '), ''))));
  end loop;
  perform set_config('lab.quiet', '', true);
  perform public.lab_unwear(sub, cl);
  if not coalesce((p_opts ->> 'quiet')::boolean, false) then
    perform public.lab_note(who, 'lab_spawn', format('made %s test heroes (%s...)', made, case when v_natural then 'natural names' else base end));
  end if;
  return res;
end $$;
revoke all on function public.lab_spawn(integer, jsonb) from public, anon;
grant execute on function public.lab_spawn(integer, jsonb) to authenticated;

-- ===============================================================================================================
-- 8. Chat lines (admins add and remove lines on the lab screen). {place} and {monster} are filled in.
-- ===============================================================================================================
insert into public.lab_phrases (lang, kind, scope, body)
select 'en', v.kind, v.scope, v.body from (values
  ('any', 'both', 'hello all'),
  ('any', 'both', 'hey everyone'),
  ('any', 'both', 'morning all'),
  ('any', 'both', 'evening everyone'),
  ('any', 'both', 'good hunting, all'),
  ('any', 'both', 'night all, see you tomorrow'),
  ('any', 'both', 'brb, tea'),
  ('any', 'both', 'back'),
  ('any', 'both', 'ty'),
  ('any', 'both', 'np'),
  ('any', 'both', 'lol'),
  ('any', 'both', 'gg'),
  ('any', 'both', 'nice'),
  ('any', 'both', 'thanks for the help earlier!'),
  ('any', 'both', 'that was close'),
  ('any', 'both', 'finally got a decent drop'),
  ('any', 'both', 'this game eats my evenings'),
  ('any', 'both', 'one more fight and then sleep. I said that an hour ago'),
  ('any', 'both', 'almost died to a pack, three of them at once'),
  ('any', 'both', 'forgot to buy bandages again'),
  ('any', 'both', 'potions are cheap, buy more than you think you need'),
  ('any', 'both', 'my bag is always full, how do you all deal with it?'),
  ('any', 'both', 'auto-dismantle saved my bag'),
  ('any', 'both', 'what do you do with junk gear, dismantle or sell?'),
  ('any', 'both', 'the smith ate all my gold'),
  ('any', 'both', 'enchanting is a gold sink, but it is fun'),
  ('any', 'both', 'crafted my first rare today'),
  ('any', 'both', 'saving up for a horse'),
  ('any', 'both', 'my horse was worth every coin'),
  ('any', 'both', 'got ambushed on the road again'),
  ('any', 'both', 'the map is bigger than I thought'),
  ('any', 'both', 'the roads between lands take forever on foot'),
  ('any', 'both', 'cooking is underrated, the food bonuses are nice'),
  ('any', 'both', 'fishing is oddly relaxing'),
  ('any', 'both', 'does anyone read the guide? it helped me a lot'),
  ('any', 'both', 'the skill web is huge, took me an hour to plan'),
  ('any', 'both', 'free advice: put some points into health early'),
  ('any', 'both', 'mana runs out so fast in long fights'),
  ('any', 'both', 'I keep forgetting to use my skills'),
  ('any', 'both', 'Auto-Battle while I make dinner, perfect'),
  ('any', 'both', 'resetting skills is expensive, think twice'),
  ('any', 'both', 'which class is good for playing alone?'),
  ('any', 'both', 'what level are you all?'),
  ('any', 'both', 'which kingdom did you all pick?'),
  ('any', 'both', 'how do sieges work? never tried one'),
  ('any', 'both', 'the duel ladder is brutal'),
  ('any', 'both', 'that world boss hits like a cart'),
  ('any', 'both', 'the guardian on the last floor is no joke'),
  ('any', 'both', 'two-bar bosses are a pain, in a good way'),
  ('any', 'both', 'night is dangerous out there, take a torch'),
  ('any', 'both', 'rain again'),
  ('any', 'both', 'first time I see a rare monster and I am out of mana'),
  ('any', 'both', 'leveled up, finally'),
  ('any', 'both', 'what a drop, did not expect that'),
  ('any', 'both', 'is trading with other players safe? first time for me'),
  ('any', 'both', 'I should really sort my bag'),
  ('any', 'both', 'ok, last road for today'),
  ('any', 'both', 'how many kills until Auto-Battle unlocks? I lost count'),
  ('any', 'both', 'companions help more than I expected'),
  ('any', 'both', 'need to visit a trainer soon'),
  ('any', 'both', 'bounties pay better than I thought'),
  ('any', 'both', 'so many lands, so little time'),
  ('any', 'both', 'slow day'),
  ('any', 'both', 'afk a few minutes'),
  ('any', 'global', 'anyone up for a dungeon later?'),
  ('any', 'global', 'looking for a party, anything goes'),
  ('any', 'global', 'need two more for a party'),
  ('any', 'global', 'party forming, any class welcome'),
  ('any', 'global', 'need a healer for a lair, anyone?'),
  ('any', 'global', 'our guild is recruiting, all levels welcome'),
  ('any', 'global', 'any guild taking new players?'),
  ('any', 'global', 'anyone want to duel? just for fun'),
  ('any', 'global', 'is there a siege tonight?'),
  ('any', 'global', 'who holds the lands in the north now?'),
  ('any', 'global', 'is the auction worth checking today?'),
  ('any', 'global', 'selling a few spare herbs, write to me'),
  ('any', 'global', 'buying iron ore if anyone has extra'),
  ('any', 'global', 'anyone selling a good bow?'),
  ('any', 'global', 'looking for a shield, middle levels'),
  ('any', 'global', 'anyone know where to find good leather?'),
  ('any', 'global', 'what is a good place to level around 10?'),
  ('any', 'global', 'where do you hunt at level 20?'),
  ('any', 'global', 'has anyone tried the deeper dungeon floors?'),
  ('any', 'global', 'put some cheap potions on the auction, help yourselves'),
  ('any', 'global', 'anyone awake?'),
  ('any', 'global', 'quiet today'),
  ('any', 'global', 'gz to whoever just took that land'),
  ('any', 'global', 'looking for a crafter who makes rings'),
  ('any', 'global', 'what do the kingdoms even fight about? asking for lore'),
  ('wild', 'place', 'anyone hunting around here?'),
  ('wild', 'place', 'anyone else here?'),
  ('wild', 'place', 'this spot is good xp'),
  ('wild', 'place', 'watch out for packs here'),
  ('wild', 'place', 'got a nice drop here just now'),
  ('wild', 'place', 'want to group up here?'),
  ('wild', 'place', 'need help with a tough one here'),
  ('wild', 'place', 'careful with the {monster}, it hits harder than it looks'),
  ('wild', 'place', 'the {monster} here drops decent stuff'),
  ('wild', 'place', 'hi! here for the {monster} too?'),
  ('wild', 'place', 'gathering here is not bad'),
  ('wild', 'place', 'one more fight, then back to town'),
  ('wild', 'place', 'is there a lair near here?'),
  ('wild', 'both', '{place} is quiet today'),
  ('wild', 'both', 'hunting {monster} for a while'),
  ('wild', 'both', 'low on potions, heading back soon'),
  ('wild', 'both', 'anyone been to {place}? worth staying?'),
  ('wild', 'both', 'the {monster} finally dropped something good'),
  ('wild', 'both', 'I am in {place} if anyone wants to hunt together'),
  ('city', 'place', 'where is the smith in this town?'),
  ('city', 'place', 'is the apothecary here any good?'),
  ('city', 'place', 'which way to the stables?'),
  ('city', 'place', 'is there a guild hall here?'),
  ('city', 'place', 'anyone heading out? I will join'),
  ('city', 'place', 'looking for a party before I leave town'),
  ('city', 'place', 'anyone crafting here? I need a blade'),
  ('city', 'place', 'hi all, just passing through'),
  ('city', 'both', 'just in town to empty my bags'),
  ('city', 'both', 'selling junk, then back to the wilds'),
  ('city', 'both', 'quick stop in {place}, then out again'),
  ('city', 'both', '{place} is busy today'),
  ('city', 'both', 'the tavern is the best part of any town'),
  ('city', 'both', 'spent everything at the smith again'),
  ('city', 'both', 'restocking potions in {place}')
) v(kind, scope, body)
on conflict (lang, body) do nothing;

insert into public.lab_phrases (lang, kind, scope, body)
select 'ua', v.kind, v.scope, v.body from (values
  ('any', 'both', 'привіт усім'),
  ('any', 'both', 'всім привіт'),
  ('any', 'both', 'доброго ранку всім'),
  ('any', 'both', 'доброго вечора'),
  ('any', 'both', 'вдалого полювання всім'),
  ('any', 'both', 'добраніч, до завтра'),
  ('any', 'both', 'зараз повернусь, чай'),
  ('any', 'both', 'я тут'),
  ('any', 'both', 'дяк'),
  ('any', 'both', 'нема за що'),
  ('any', 'both', 'хах'),
  ('any', 'both', 'гг'),
  ('any', 'both', 'клас'),
  ('any', 'both', 'дякую за допомогу!'),
  ('any', 'both', 'оце було близько'),
  ('any', 'both', 'нарешті випало щось путнє'),
  ('any', 'both', 'ця гра з''їдає мої вечори'),
  ('any', 'both', 'ще один бій і спати. я це казав годину тому'),
  ('any', 'both', 'ледь не помер, напали одразу троє'),
  ('any', 'both', 'знову забув купити бинти'),
  ('any', 'both', 'зілля дешеві, беріть більше, ніж здається треба'),
  ('any', 'both', 'у мене постійно повна сумка, що ви з цим робите?'),
  ('any', 'both', 'авторозбирання врятувало мою сумку'),
  ('any', 'both', 'що ви робите з мотлохом, розбираєте чи продаєте?'),
  ('any', 'both', 'коваль з''їв усе моє золото'),
  ('any', 'both', 'зачарування жере золото, але це цікаво'),
  ('any', 'both', 'сьогодні зробив першу рідкісну річ'),
  ('any', 'both', 'збираю на коня'),
  ('any', 'both', 'кінь вартий кожної монети'),
  ('any', 'both', 'знову засідка на дорозі'),
  ('any', 'both', 'мапа більша, ніж я думав'),
  ('any', 'both', 'пішки між землями йти цілу вічність'),
  ('any', 'both', 'кулінарію недооцінюють, бонуси від їжі хороші'),
  ('any', 'both', 'риболовля дивно заспокоює'),
  ('any', 'both', 'хтось читає довідник? мені дуже допоміг'),
  ('any', 'both', 'дерево навичок величезне, годину планував'),
  ('any', 'both', 'порада: вкладайте трохи в здоров''я на початку'),
  ('any', 'both', 'мана в довгих боях закінчується миттєво'),
  ('any', 'both', 'постійно забуваю тиснути навички'),
  ('any', 'both', 'автобій, поки готую вечерю. ідеально'),
  ('any', 'both', 'скидати навички дорого, подумайте двічі'),
  ('any', 'both', 'який клас добрий для гри наодинці?'),
  ('any', 'both', 'якого ви всі рівня?'),
  ('any', 'both', 'яке королівство ви обрали?'),
  ('any', 'both', 'як працюють облоги? ще не пробував'),
  ('any', 'both', 'дуельний рейтинг безжальний'),
  ('any', 'both', 'світовий бос б''є як віз'),
  ('any', 'both', 'вартовий на останньому поверсі це не жарти'),
  ('any', 'both', 'вночі там небезпечно, беріть смолоскип'),
  ('any', 'both', 'знову дощ'),
  ('any', 'both', 'вперше бачу рідкісного монстра, а мани нема'),
  ('any', 'both', 'нарешті новий рівень'),
  ('any', 'both', 'оце так здобич, не чекав'),
  ('any', 'both', 'торгувати з іншими гравцями безпечно? я вперше'),
  ('any', 'both', 'треба нарешті розібрати сумку'),
  ('any', 'both', 'все, остання дорога на сьогодні'),
  ('any', 'both', 'скільки ще перемог до автобою? я збився з рахунку'),
  ('any', 'both', 'супутники допомагають більше, ніж я думав'),
  ('any', 'both', 'за голови платять краще, ніж я думав'),
  ('any', 'both', 'стільки земель і так мало часу'),
  ('any', 'both', 'тихий день'),
  ('any', 'both', 'відійду на кілька хвилин'),
  ('any', 'global', 'хтось піде в підземелля пізніше?'),
  ('any', 'global', 'шукаю групу, на будь-що'),
  ('any', 'global', 'треба ще двоє в групу'),
  ('any', 'global', 'збираю групу, беремо будь-який клас'),
  ('any', 'global', 'потрібен цілитель на лігво, є хтось?'),
  ('any', 'global', 'наша гільдія набирає людей, беремо всі рівні'),
  ('any', 'global', 'яка гільдія бере новачків?'),
  ('any', 'global', 'хто на дуель? просто заради інтересу'),
  ('any', 'global', 'сьогодні буде облога?'),
  ('any', 'global', 'хто зараз тримає землі на півночі?'),
  ('any', 'global', 'на аукціоні сьогодні є щось варте уваги?'),
  ('any', 'global', 'продам трохи зайвих трав, пишіть'),
  ('any', 'global', 'куплю залізну руду, якщо в когось є зайва'),
  ('any', 'global', 'хтось продає хороший лук?'),
  ('any', 'global', 'шукаю щит на середні рівні'),
  ('any', 'global', 'хтось знає, де брати хорошу шкіру?'),
  ('any', 'global', 'де добре качатися на десятому рівні?'),
  ('any', 'global', 'де ви полюєте на двадцятому?'),
  ('any', 'global', 'хтось ходив на глибші поверхи підземель?'),
  ('any', 'global', 'є хто живий?'),
  ('any', 'global', 'тихо сьогодні'),
  ('any', 'global', 'шукаю майстра, який робить персні'),
  ('wild', 'place', 'хтось полює тут поруч?'),
  ('wild', 'place', 'є тут ще хтось?'),
  ('wild', 'place', 'тут непоганий досвід'),
  ('wild', 'place', 'обережно, тут ходять зграями'),
  ('wild', 'place', 'щойно тут випала гарна річ'),
  ('wild', 'place', 'може, об''єднаємось?'),
  ('wild', 'place', 'допоможіть з одним міцним, будь ласка'),
  ('wild', 'place', 'збирати тут непогано'),
  ('wild', 'place', 'ще один бій і назад у місто'),
  ('wild', 'place', 'тут поблизу є лігво?'),
  ('wild', 'both', 'зілля закінчуються, скоро назад'),
  ('city', 'place', 'де в цьому місті коваль?'),
  ('city', 'place', 'аптекар тут нормальний?'),
  ('city', 'place', 'як пройти до стайні?'),
  ('city', 'place', 'тут є зала гільдій?'),
  ('city', 'place', 'хтось виходить з міста? я з вами'),
  ('city', 'place', 'шукаю групу, перш ніж іти з міста'),
  ('city', 'place', 'хтось тут кує? мені потрібен клинок'),
  ('city', 'place', 'привіт, я тут проїздом'),
  ('city', 'both', 'зайшов у місто тільки спорожнити сумку'),
  ('city', 'both', 'продам мотлох і знову в дикі землі'),
  ('city', 'both', 'таверна це найкраще, що є в будь-якому місті'),
  ('city', 'both', 'знову все залишив у коваля')
) v(kind, scope, body)
on conflict (lang, body) do nothing;

-- ===============================================================================================================
-- 9. Ukrainian for the new chat tab and the v0.31.6 patch notes
-- ===============================================================================================================
with t(k, uk, src) as (values
  ('Location', 'Локація', 'Location'),
  ('Say to those in this place…', 'Скажіть тим, хто в цьому місці…', 'Say to those in this place…'),
  ('Nobody has spoken in this place lately. Only heroes who stand here hear what you say.', 'Останнім часом тут ніхто нічого не казав. Вас чують лише герої, які стоять у цьому місці.', 'Nobody has spoken in this place lately. Only heroes who stand here hear what you say.'),
  ('Location chat', 'Чат локації', 'Location chat'),
  ('New chat tab: 📍 Location. What you say there is heard only by the heroes who stand in the same place as you: ask who is hunting here, find a party at the gate, greet whoever walks in. The tab follows you from place to place and shows what was said there in the last two hours. Lines can be reported like anywhere else.', 'Нова вкладка чату: 📍 Локація. Те, що ви там кажете, чують лише герої, які стоять у тому самому місці, що й ви: спитайте, хто тут полює, знайдіть групу біля брами, привітайтеся з тим, хто щойно прийшов. Вкладка йде за вами з місця на місце й показує, що там казали за останні дві години. На репліки можна скаржитися, як і всюди.', 'New chat tab: 📍 Location. What you say there is heard only by the heroes who stand in the same place as you: ask who is hunting here, find a party at the gate, greet whoever walks in. The tab follows you from place to place and shows what was said there in the last two hours. Lines can be reported like anywhere else.'),
  ('Behind the scenes: more tools for the team''s test lab.', 'За лаштунками: нові інструменти для тестової лабораторії команди.', 'Behind the scenes: more tools for the team''s test lab.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.31.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
