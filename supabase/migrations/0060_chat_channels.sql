-- v0.9.1: chat channels. Global and System already live in chat_messages (kind player/system) and
-- Guild in guild_chat. New: Party chat (party_chat) and two admin-only channels in admin_chat:
-- Admin (admins talking) and Admin System (every admin action, written by a trigger).
-- Safe to run again.

-- ---------------------------------------------------------------------------
-- Party chat
-- ---------------------------------------------------------------------------
create table if not exists public.party_chat (
  id           bigint generated always as identity primary key,
  party_id     bigint not null references public.parties(id) on delete cascade,
  character_id uuid references public.characters(id) on delete set null,
  author       text not null,
  kind         text not null default 'player' check (kind in ('player', 'system')),
  body         text not null check (char_length(body) between 1 and 280),
  created_at   timestamptz not null default now()
);
create index if not exists party_chat_party on public.party_chat (party_id, id desc);
alter table public.party_chat enable row level security;
-- party_members is not readable by players, so the policy asks a definer function.
create or replace function public.my_party_id() returns bigint
language sql stable security definer set search_path = public as $$
  select m.party_id from public.party_members m join public.characters c on c.id = m.character_id
   where c.user_id = auth.uid()
$$;
grant execute on function public.my_party_id() to authenticated;
drop policy if exists "members read party chat" on public.party_chat;
create policy "members read party chat" on public.party_chat for select to authenticated using (party_id = public.my_party_id());
grant select on public.party_chat to authenticated;

create or replace function public.party_chat_note(p_party bigint, p_msg text) returns void
language sql security definer set search_path = public as $$
  insert into public.party_chat (party_id, author, kind, body) values (p_party, 'Party', 'system', left(p_msg, 280));
  delete from public.party_chat where party_id = p_party
     and id < (select max(id) - 200 from public.party_chat where party_id = p_party);
$$;

create or replace function public.party_say(p_body text) returns void
language plpgsql security definer set search_path = public as $$
declare
  c public.characters;
  pid bigint;
  b text := trim(coalesce(p_body, ''));
begin
  select * into c from public.characters where user_id = auth.uid();
  if c.id is null then raise exception 'Create a hero to chat'; end if;
  select party_id into pid from public.party_members where character_id = c.id;
  if pid is null then raise exception 'You are not in a party'; end if;
  if b = '' then raise exception 'Say something'; end if;
  if c.last_chat_at is not null and now() - c.last_chat_at < interval '1 second' then
    raise exception 'Slow down a little';
  end if;
  update public.characters set last_chat_at = now() where id = c.id;
  insert into public.party_chat (party_id, character_id, author, body) values (pid, c.id, c.name, left(b, 280));
  delete from public.party_chat where party_id = pid
     and id < (select max(id) - 200 from public.party_chat where party_id = pid);
end $$;

-- "X joined / left the party" lines.
create or replace function public.party_members_note() returns trigger
language plpgsql security definer set search_path = public as $$
declare n text;
begin
  if tg_op = 'INSERT' then
    select name into n from public.characters where id = new.character_id;
    perform public.party_chat_note(new.party_id, format('%s joined the party.', coalesce(n, 'Someone')));
  elsif exists (select 1 from public.parties where id = old.party_id) then
    select name into n from public.characters where id = old.character_id;
    perform public.party_chat_note(old.party_id, format('%s left the party.', coalesce(n, 'Someone')));
  end if;
  return null;
end $$;
drop trigger if exists party_members_note on public.party_members;
create trigger party_members_note after insert or delete on public.party_members
  for each row execute function public.party_members_note();

-- ---------------------------------------------------------------------------
-- Admin chat and Admin System
-- ---------------------------------------------------------------------------
create table if not exists public.admin_chat (
  id           bigint generated always as identity primary key,
  character_id uuid references public.characters(id) on delete set null,
  author       text not null,
  kind         text not null default 'player' check (kind in ('player', 'system')),
  body         text not null check (char_length(body) between 1 and 500),
  created_at   timestamptz not null default now()
);
create index if not exists admin_chat_kind on public.admin_chat (kind, id desc);
alter table public.admin_chat enable row level security;
drop policy if exists "admins read admin chat" on public.admin_chat;
create policy "admins read admin chat" on public.admin_chat for select to authenticated using (public.is_admin());
grant select on public.admin_chat to authenticated;
grant execute on function public.is_admin() to authenticated;

create or replace function public.admin_say(p_body text) returns void
language plpgsql security definer set search_path = public as $$
declare
  who text := public.admin_check();
  b text := trim(coalesce(p_body, ''));
begin
  if b = '' then raise exception 'Say something'; end if;
  insert into public.admin_chat (character_id, author, body)
    values ((select id from public.characters where user_id = auth.uid()), who, left(b, 500));
  delete from public.admin_chat where kind = 'player'
     and id < (select max(id) - 500 from public.admin_chat where kind = 'player');
end $$;

-- Every admin action also shows up in the Admin System channel.
create or replace function public.admin_actions_note() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.admin_chat (author, kind, body)
    values (new.admin_name, 'system',
            left(format('%s: %s%s%s', new.admin_name, new.action,
                        case when new.target_name is not null then ' → ' || new.target_name else '' end,
                        case when coalesce(new.detail, '') <> '' then ' (' || new.detail || ')' else '' end), 500));
  delete from public.admin_chat where kind = 'system'
     and id < (select max(id) - 500 from public.admin_chat where kind = 'system');
  return null;
end $$;
drop trigger if exists admin_actions_note on public.admin_actions;
create trigger admin_actions_note after insert on public.admin_actions
  for each row execute function public.admin_actions_note();

revoke execute on function public.party_chat_note(bigint, text), public.party_members_note(), public.admin_actions_note()
  from public, anon, authenticated;
revoke execute on function public.party_say(text), public.admin_say(text) from public, anon;
grant execute on function public.party_say(text), public.admin_say(text) to authenticated;

do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'party_chat') then
      alter publication supabase_realtime add table public.party_chat;
    end if;
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'admin_chat') then
      alter publication supabase_realtime add table public.admin_chat;
    end if;
  end if;
end $$;
