-- v0.4.4: guilds (part 1 of guilds and land conquest).
--
-- A hero founds a guild, or asks to join one, at the Guild hall of a city. Once in a guild the
-- roster, requests and guild chat work from anywhere. Ranks: leader (one per guild), officer, member.
-- Later parts let guilds besiege lands (regions.owner_kind = 'guild', owner_ref = guilds.id::text)
-- and build settlements in them.
--
-- Numbers are guesses awaiting Arsen: founding costs 500 gold at level 10, 20 members per guild,
-- 3 open join requests per hero.

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------

create table public.guilds (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (name ~ '^[A-Za-z][A-Za-z '' -]{2,23}$'),
  tag         text not null check (tag ~ '^[A-Z0-9]{2,4}$'),
  motto       text not null default '' check (char_length(motto) <= 140),
  color       text not null default '#c9a14a' check (color ~ '^#[0-9a-fA-F]{6}$'),
  open        boolean not null default false,     -- true: anyone at a guild hall joins without asking
  founded_in  text references public.zones(id),
  created_at  timestamptz not null default now()
);
create unique index guilds_name_key on public.guilds (lower(name));
create unique index guilds_tag_key  on public.guilds (tag);

create table public.guild_members (
  character_id uuid primary key references public.characters(id) on delete cascade,
  guild_id     uuid not null references public.guilds(id) on delete cascade,
  rank         text not null default 'member' check (rank in ('leader', 'officer', 'member')),
  joined_at    timestamptz not null default now()
);
create index guild_members_guild on public.guild_members (guild_id);
create unique index guild_one_leader on public.guild_members (guild_id) where rank = 'leader';

create table public.guild_requests (
  character_id uuid not null references public.characters(id) on delete cascade,
  guild_id     uuid not null references public.guilds(id) on delete cascade,
  created_at   timestamptz not null default now(),
  primary key (character_id, guild_id)
);

create table public.guild_chat (
  id           bigint generated always as identity primary key,
  guild_id     uuid not null references public.guilds(id) on delete cascade,
  character_id uuid references public.characters(id) on delete set null,
  author       text not null,
  kind         text not null default 'player' check (kind in ('player', 'system')),
  body         text not null check (char_length(body) between 1 and 280),
  created_at   timestamptz not null default now()
);
create index guild_chat_guild on public.guild_chat (guild_id, id desc);

alter table public.guilds         enable row level security;
alter table public.guild_members  enable row level security;
alter table public.guild_requests enable row level security;
alter table public.guild_chat     enable row level security;

create policy "guilds are public"  on public.guilds        for select to authenticated using (true);
create policy "rosters are public" on public.guild_members for select to authenticated using (true);
create policy "own or officer requests" on public.guild_requests for select to authenticated using (
  character_id in (select id from public.characters where user_id = auth.uid())
  or guild_id in (select m.guild_id from public.guild_members m join public.characters c on c.id = m.character_id
                   where c.user_id = auth.uid() and m.rank in ('leader', 'officer')));
create policy "members read guild chat" on public.guild_chat for select to authenticated using (
  guild_id in (select m.guild_id from public.guild_members m join public.characters c on c.id = m.character_id
                where c.user_id = auth.uid()));
grant select on public.guilds, public.guild_members, public.guild_requests, public.guild_chat to authenticated;

-- The Guild hall in Hearthmoor.
alter table public.city_spots drop constraint city_spots_kind_check;
alter table public.city_spots add constraint city_spots_kind_check
  check (kind in ('gate', 'quests', 'apothecary', 'smith', 'auction', 'trainer', 'guild'));
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort) values
('hm_guildhall', 'hearthmoor', 'Guild hall', 'guild', 'guildmaster', 'town', 17, 6,
 'Banners of every company in the valley hang from the rafters. Odile Varn keeps the rolls and takes the fees.', 12);

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

create or replace function public.guild_found_cost()  returns int language sql immutable as $$ select 500 $$;
create or replace function public.guild_found_level() returns int language sql immutable as $$ select 10 $$;
create or replace function public.guild_max_members() returns int language sql immutable as $$ select 20 $$;

create or replace function public.guild_note(p_guild uuid, p_msg text) returns void
language sql security definer set search_path = public as $$
  insert into public.guild_chat (guild_id, author, kind, body) values (p_guild, 'Guild', 'system', left(p_msg, 280));
  delete from public.guild_chat where guild_id = p_guild
     and id < (select max(id) - 300 from public.guild_chat where guild_id = p_guild);
$$;

-- My membership, or an empty row.
create or replace function public.my_guild_member() returns public.guild_members
language sql stable security definer set search_path = public as $$
  select m.* from public.guild_members m join public.characters c on c.id = m.character_id where c.user_id = auth.uid()
$$;

-- Raises unless I am in a guild with at least this rank.
create or replace function public.guild_require(p_min text default 'member') returns public.guild_members
language plpgsql stable security definer set search_path = public as $$
declare m public.guild_members;
begin
  m := public.my_guild_member();
  if m.character_id is null then raise exception 'You are not in a guild'; end if;
  if p_min = 'officer' and m.rank = 'member' then raise exception 'Only officers and the leader can do that'; end if;
  if p_min = 'leader' and m.rank <> 'leader' then raise exception 'Only the guild leader can do that'; end if;
  return m;
end $$;

create or replace function public.guild_join_now(p_char uuid, p_guild uuid) returns void
language plpgsql security definer set search_path = public as $$
declare n int; who text;
begin
  select count(*) into n from public.guild_members where guild_id = p_guild;
  if n >= public.guild_max_members() then raise exception 'That guild is full (% members)', public.guild_max_members(); end if;
  insert into public.guild_members (character_id, guild_id, rank) values (p_char, p_guild, 'member');
  delete from public.guild_requests where character_id = p_char;
  select name into who from public.characters where id = p_char;
  perform public.guild_note(p_guild, format('%s joined the guild.', who));
  perform public.write_log(p_char, 'info', format('You joined %s.', (select name from public.guilds where id = p_guild)));
end $$;

-- ---------------------------------------------------------------------------
-- At the Guild hall
-- ---------------------------------------------------------------------------

create or replace function public.guild_found(p_name text, p_tag text, p_motto text default '')
returns uuid language plpgsql security definer set search_path = public as $$
declare c public.characters; g uuid; nm text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  tg text := upper(btrim(coalesce(p_tag, '')));
begin
  c := public.city_require('guild', 'guildmaster');
  if exists (select 1 from public.guild_members where character_id = c.id) then raise exception 'Leave your guild first'; end if;
  if c.level < public.guild_found_level() then raise exception 'You need level % to found a guild', public.guild_found_level(); end if;
  if c.gold < public.guild_found_cost() then raise exception 'Founding a guild costs % gold', public.guild_found_cost(); end if;
  if nm !~ '^[A-Za-z][A-Za-z '' -]{2,23}$' then
    raise exception 'Guild name must be 3-24 letters (spaces, - and '' allowed) and start with a letter';
  end if;
  if tg !~ '^[A-Z0-9]{2,4}$' then raise exception 'Tag must be 2-4 letters or numbers'; end if;
  if exists (select 1 from public.guilds where lower(name) = lower(nm)) then raise exception 'A guild with that name already exists'; end if;
  if exists (select 1 from public.guilds where tag = tg) then raise exception 'That tag is taken'; end if;
  update public.characters set gold = gold - public.guild_found_cost() where id = c.id;
  insert into public.guilds (name, tag, motto, founded_in) values (nm, tg, left(btrim(coalesce(p_motto, '')), 140), c.location)
    returning id into g;
  insert into public.guild_members (character_id, guild_id, rank) values (c.id, g, 'leader');
  delete from public.guild_requests where character_id = c.id;
  perform public.guild_note(g, format('%s founded %s.', c.name, nm));
  perform public.write_log(c.id, 'info', format('You founded the guild %s [%s] for %s gold.', nm, tg, public.guild_found_cost()));
  perform public.system_chat(format('%s founded a new guild: %s [%s].', c.name, nm, tg));
  return g;
end $$;

-- Ask to join (or join at once if the guild is open).
create or replace function public.guild_request(p_guild uuid) returns text
language plpgsql security definer set search_path = public as $$
declare c public.characters; g public.guilds;
begin
  c := public.city_require('guild', 'guildmaster');
  if exists (select 1 from public.guild_members where character_id = c.id) then raise exception 'Leave your guild first'; end if;
  select * into g from public.guilds where id = p_guild;
  if g.id is null then raise exception 'No such guild'; end if;
  if g.open then
    perform public.guild_join_now(c.id, g.id);
    return 'joined';
  end if;
  if exists (select 1 from public.guild_requests where character_id = c.id and guild_id = g.id) then
    raise exception 'You already asked to join %', g.name;
  end if;
  if (select count(*) from public.guild_requests where character_id = c.id) >= 3 then
    raise exception 'You can ask at most 3 guilds at once. Withdraw a request first';
  end if;
  insert into public.guild_requests (character_id, guild_id) values (c.id, g.id);
  perform public.guild_note(g.id, format('%s (level %s) asks to join.', c.name, c.level));
  return 'asked';
end $$;

create or replace function public.guild_withdraw(p_guild uuid) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  delete from public.guild_requests where character_id = c.id and guild_id = p_guild;
end $$;

-- ---------------------------------------------------------------------------
-- Running a guild (from anywhere)
-- ---------------------------------------------------------------------------

create or replace function public.guild_answer(p_char uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); who text;
begin
  if not exists (select 1 from public.guild_requests where character_id = p_char and guild_id = m.guild_id) then
    raise exception 'That request is gone';
  end if;
  if p_accept then
    perform public.guild_join_now(p_char, m.guild_id);
  else
    delete from public.guild_requests where character_id = p_char and guild_id = m.guild_id;
    select name into who from public.characters where id = p_char;
    perform public.guild_note(m.guild_id, format('%s''s request was turned down.', who));
  end if;
end $$;

create or replace function public.guild_leave() returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('member'); who text; n int;
begin
  select count(*) into n from public.guild_members where guild_id = m.guild_id;
  if m.rank = 'leader' and n > 1 then raise exception 'Hand leadership to someone else first, or disband the guild'; end if;
  select name into who from public.characters where id = m.character_id;
  if n = 1 then
    perform public.system_chat(format('%s has been disbanded.', (select name from public.guilds where id = m.guild_id)));
    delete from public.guilds where id = m.guild_id;
  else
    delete from public.guild_members where character_id = m.character_id;
    perform public.guild_note(m.guild_id, format('%s left the guild.', who));
  end if;
  perform public.write_log(m.character_id, 'info', 'You left your guild.');
end $$;

create or replace function public.guild_kick(p_char uuid) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); t public.guild_members; who text;
begin
  select * into t from public.guild_members where character_id = p_char and guild_id = m.guild_id;
  if t.character_id is null then raise exception 'They are not in your guild'; end if;
  if t.character_id = m.character_id then raise exception 'Use Leave guild instead'; end if;
  if t.rank = 'leader' or (m.rank = 'officer' and t.rank = 'officer') then raise exception 'You cannot remove someone of your rank or higher'; end if;
  delete from public.guild_members where character_id = p_char;
  select name into who from public.characters where id = p_char;
  perform public.guild_note(m.guild_id, format('%s was removed from the guild.', who));
  perform public.write_log(p_char, 'info', format('You were removed from %s.', (select name from public.guilds where id = m.guild_id)));
end $$;

-- Leader only. p_rank 'leader' hands over leadership (the old leader becomes an officer).
create or replace function public.guild_set_rank(p_char uuid, p_rank text) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('leader'); t public.guild_members; who text;
begin
  if p_rank not in ('leader', 'officer', 'member') then raise exception 'Unknown rank'; end if;
  select * into t from public.guild_members where character_id = p_char and guild_id = m.guild_id;
  if t.character_id is null then raise exception 'They are not in your guild'; end if;
  if t.character_id = m.character_id then raise exception 'You are already the leader'; end if;
  select name into who from public.characters where id = p_char;
  if p_rank = 'leader' then
    update public.guild_members set rank = 'officer' where character_id = m.character_id;
    update public.guild_members set rank = 'leader' where character_id = p_char;
    perform public.guild_note(m.guild_id, format('%s now leads the guild.', who));
  else
    update public.guild_members set rank = p_rank where character_id = p_char;
    perform public.guild_note(m.guild_id, format('%s is now %s.', who, case p_rank when 'officer' then 'an officer' else 'a member' end));
  end if;
end $$;

create or replace function public.guild_settings(p_motto text, p_open boolean, p_color text) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer');
begin
  if p_color is not null and p_color !~ '^#[0-9a-fA-F]{6}$' then raise exception 'Pick a colour'; end if;
  update public.guilds set motto = left(btrim(coalesce(p_motto, motto)), 140), open = coalesce(p_open, open),
         color = coalesce(p_color, color)
   where id = m.guild_id;
end $$;

create or replace function public.guild_disband() returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('leader'); g public.guilds;
begin
  select * into g from public.guilds where id = m.guild_id;
  insert into public.adventure_log (character_id, kind, body)
    select character_id, 'info', format('%s has been disbanded.', g.name) from public.guild_members where guild_id = g.id;
  delete from public.guilds where id = g.id;
  perform public.system_chat(format('%s [%s] has been disbanded.', g.name, g.tag));
end $$;

create or replace function public.guild_say(p_body text) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('member'); c public.characters; b text := btrim(coalesce(p_body, ''));
begin
  select * into c from public.characters where id = m.character_id;
  if b = '' then return; end if;
  if c.last_chat_at is not null and now() - c.last_chat_at < interval '2 seconds' then
    raise exception 'Slow down a little';
  end if;
  update public.characters set last_chat_at = now() where id = c.id;
  insert into public.guild_chat (guild_id, character_id, author, body) values (m.guild_id, c.id, c.name, left(b, 280));
  delete from public.guild_chat where guild_id = m.guild_id
     and id < (select max(id) - 300 from public.guild_chat where guild_id = m.guild_id);
end $$;

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

-- Every guild, biggest first, for the Guild hall list.
create or replace function public.guild_list(p_search text default '') returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by (x->>'members')::int desc, x->>'name'), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', g.id, 'name', g.name, 'tag', g.tag, 'motto', g.motto, 'color', g.color, 'open', g.open,
      'created_at', g.created_at,
      'members', (select count(*) from public.guild_members m where m.guild_id = g.id),
      'max_members', public.guild_max_members(),
      'leader', (select c.name from public.guild_members m join public.characters c on c.id = m.character_id
                  where m.guild_id = g.id and m.rank = 'leader'),
      'avg_level', (select round(avg(c.level)) from public.guild_members m join public.characters c on c.id = m.character_id
                     where m.guild_id = g.id),
      'lands', (select coalesce(jsonb_agg(r.name order by r.sort), '[]'::jsonb) from public.regions r
                 where r.owner_kind = 'guild' and r.owner_ref = g.id::text)
    ) as x
    from public.guilds g
    where coalesce(p_search, '') = '' or g.name ilike '%' || p_search || '%' or g.tag ilike '%' || p_search || '%'
    limit 100
  ) s
$$;

-- Everything the Guild tab needs about me.
create or replace function public.my_guild() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); m public.guild_members; g public.guilds;
begin
  if c.id is null then return null; end if;
  select * into m from public.guild_members where character_id = c.id;
  if m.character_id is null then
    return jsonb_build_object(
      'guild', null,
      'found_cost', public.guild_found_cost(), 'found_level', public.guild_found_level(),
      'max_members', public.guild_max_members(),
      'my_requests', (select coalesce(jsonb_agg(jsonb_build_object('guild_id', g2.id, 'name', g2.name, 'tag', g2.tag,
                        'created_at', r.created_at) order by r.created_at), '[]'::jsonb)
                       from public.guild_requests r join public.guilds g2 on g2.id = r.guild_id where r.character_id = c.id));
  end if;
  select * into g from public.guilds where id = m.guild_id;
  return jsonb_build_object(
    'guild', to_jsonb(g),
    'rank', m.rank,
    'found_cost', public.guild_found_cost(), 'found_level', public.guild_found_level(),
    'max_members', public.guild_max_members(),
    'members', (select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'level', x.level, 'class', x.class,
                  'rank', gm.rank, 'joined_at', gm.joined_at)
                  order by case gm.rank when 'leader' then 0 when 'officer' then 1 else 2 end, x.level desc, x.name)
                 from public.guild_members gm join public.characters x on x.id = gm.character_id where gm.guild_id = g.id),
    'requests', case when m.rank in ('leader', 'officer') then
                  (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'level', x.level, 'class', x.class,
                     'created_at', r.created_at) order by r.created_at), '[]'::jsonb)
                    from public.guild_requests r join public.characters x on x.id = r.character_id where r.guild_id = g.id)
                else '[]'::jsonb end,
    'lands', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'since', r.owner_since) order by r.sort), '[]'::jsonb)
               from public.regions r where r.owner_kind = 'guild' and r.owner_ref = g.id::text),
    'my_requests', '[]'::jsonb);
end $$;

-- ---------------------------------------------------------------------------
-- Realtime and permissions
-- ---------------------------------------------------------------------------

do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.guild_chat;
  end if;
end $$;

revoke execute on function
  public.guild_note(uuid, text), public.guild_join_now(uuid, uuid), public.my_guild_member(), public.guild_require(text)
  from public, anon, authenticated;
revoke execute on function
  public.guild_found(text, text, text), public.guild_request(uuid), public.guild_withdraw(uuid),
  public.guild_answer(uuid, boolean), public.guild_leave(), public.guild_kick(uuid), public.guild_set_rank(uuid, text),
  public.guild_settings(text, boolean, text), public.guild_disband(), public.guild_say(text),
  public.guild_list(text), public.my_guild()
  from public, anon;
grant execute on function
  public.guild_found(text, text, text), public.guild_request(uuid), public.guild_withdraw(uuid),
  public.guild_answer(uuid, boolean), public.guild_leave(), public.guild_kick(uuid), public.guild_set_rank(uuid, text),
  public.guild_settings(text, boolean, text), public.guild_disband(), public.guild_say(text),
  public.guild_list(text), public.my_guild()
  to authenticated;

select public.system_chat('Guilds have come to Hearthmoor. Visit the Guild hall to found one or ask to join.');
