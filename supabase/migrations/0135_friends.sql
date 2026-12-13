-- v0.19.7: friends and a block list (world overhaul, stage 2).
--
-- Friends: ask by hero name, the other hero accepts or declines; up to 100 friends. The list shows level,
-- class, race, guild, where they are and when they were last seen (online = seen in the last 5 minutes;
-- the client also uses its live presence list).
-- Block list: a blocked hero can't send you friend requests, party invites, trades, duel challenges or guild
-- invites (and you can't send them any either); the client hides their chat lines. Mail joins in v0.19.8.
-- Friendship doesn't change who may attack whom. Re-runnable.

create table if not exists public.friends (
  owner  uuid not null references public.characters(id) on delete cascade,
  friend uuid not null references public.characters(id) on delete cascade,
  since  timestamptz not null default now(),
  primary key (owner, friend)
);
create table if not exists public.friend_requests (
  from_id    uuid not null references public.characters(id) on delete cascade,
  to_id      uuid not null references public.characters(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (from_id, to_id)
);
create index if not exists friend_requests_to on public.friend_requests (to_id);
create table if not exists public.hero_blocks (
  owner      uuid not null references public.characters(id) on delete cascade,
  blocked    uuid not null references public.characters(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (owner, blocked)
);
create index if not exists hero_blocks_blocked on public.hero_blocks (blocked);
-- Server-only tables: read and written through the functions below.
alter table public.friends enable row level security;
alter table public.friend_requests enable row level security;
alter table public.hero_blocks enable row level security;

create or replace function public.friends_max() returns int language sql immutable as $$ select 100 $$;

-- True when either hero has blocked the other.
create or replace function public.blocked_between(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.hero_blocks where (owner = a and blocked = b) or (owner = b and blocked = a))
$$;

create or replace function public.friend_card(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', c.id, 'name', c.name, 'level', c.level, 'class', c.class, 'race', c.race,
    'online', coalesce(c.seen_at > now() - interval '5 minutes', false), 'seen_at', c.seen_at,
    'zone', c.location, 'zone_name', z.name, 'land', g.name,
    'guild', gu.tag, 'guild_name', gu.name, 'guild_color', gu.color)
    from public.characters c
    left join public.zones z on z.id = c.location
    left join public.regions g on g.id = z.region
    left join public.guild_members gm on gm.character_id = c.id
    left join public.guilds gu on gu.id = gm.guild_id
   where c.id = cid
$$;

create or replace function public.friends_state() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  return jsonb_build_object(
    'friends', coalesce((select jsonb_agg(public.friend_card(f.friend) || jsonb_build_object('since', f.since) order by x.name)
                           from public.friends f join public.characters x on x.id = f.friend where f.owner = c.id), '[]'::jsonb),
    'incoming', coalesce((select jsonb_agg(public.friend_card(r.from_id) || jsonb_build_object('at', r.created_at) order by r.created_at desc)
                            from public.friend_requests r where r.to_id = c.id), '[]'::jsonb),
    'outgoing', coalesce((select jsonb_agg(public.friend_card(r.to_id) || jsonb_build_object('at', r.created_at) order by r.created_at desc)
                            from public.friend_requests r where r.from_id = c.id), '[]'::jsonb),
    'blocked', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'at', b.created_at) order by x.name)
                           from public.hero_blocks b join public.characters x on x.id = b.blocked where b.owner = c.id), '[]'::jsonb),
    'max', public.friends_max());
end $$;

-- Ask a hero to be your friend. If they already asked you, you become friends at once.
create or replace function public.friend_add(p_name text) returns text
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); t public.characters;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into t from public.characters where lower(name) = lower(trim(p_name));
  if t.id is null then raise exception 'No hero is called %', trim(p_name) using detail = public.err_ev('e_no_hero_called', jsonb_build_array(trim(p_name))); end if;
  if t.id = c.id then raise exception 'You are already your own best friend' using detail = public.err_ev('e_friend_self', '[]'::jsonb); end if;
  if public.blocked_between(c.id, t.id) then
    raise exception 'You can''t contact % (blocked)', t.name using detail = public.err_ev('e_blocked_hero', jsonb_build_array(t.name));
  end if;
  if exists (select 1 from public.friends where owner = c.id and friend = t.id) then
    raise exception '% is already your friend', t.name using detail = public.err_ev('e_already_friend', jsonb_build_array(t.name));
  end if;
  if (select count(*) from public.friends where owner = c.id) >= public.friends_max() then
    raise exception 'Your friends list is full (% heroes)', public.friends_max() using detail = public.err_ev('e_friends_full', jsonb_build_array(public.friends_max()));
  end if;
  if exists (select 1 from public.friend_requests where from_id = t.id and to_id = c.id) then
    if (select count(*) from public.friends where owner = t.id) >= public.friends_max() then
      raise exception '%''s friends list is full', t.name using detail = public.err_ev('e_their_friends_full', jsonb_build_array(t.name));
    end if;
    insert into public.friends (owner, friend) values (c.id, t.id), (t.id, c.id) on conflict do nothing;
    delete from public.friend_requests where (from_id = c.id and to_id = t.id) or (from_id = t.id and to_id = c.id);
    perform public.write_log(t.id, 'info', format('%s is now your friend.', c.name));
    return 'friends';
  end if;
  if (select count(*) from public.friend_requests where from_id = c.id) >= 50 then
    raise exception 'You have too many friend requests waiting (50). Cancel some first' using detail = public.err_ev('e_too_many_friend_requests', '[]'::jsonb);
  end if;
  insert into public.friend_requests (from_id, to_id) values (c.id, t.id)
  on conflict (from_id, to_id) do update set created_at = now();
  perform public.write_log(t.id, 'info', format('%s wants to be your friend. Answer in the Friends tab.', c.name));
  return 'sent';
end $$;

create or replace function public.friend_answer(p_from uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); f public.characters;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into f from public.characters where id = p_from;
  if f.id is null or not exists (select 1 from public.friend_requests where from_id = p_from and to_id = c.id) then
    raise exception 'That friend request is gone' using detail = public.err_ev('e_friend_request_gone', '[]'::jsonb);
  end if;
  delete from public.friend_requests where from_id = p_from and to_id = c.id;
  if not p_accept then return; end if;
  if (select count(*) from public.friends where owner = c.id) >= public.friends_max() then
    raise exception 'Your friends list is full (% heroes)', public.friends_max() using detail = public.err_ev('e_friends_full', jsonb_build_array(public.friends_max()));
  end if;
  if (select count(*) from public.friends where owner = f.id) >= public.friends_max() then
    raise exception '%''s friends list is full', f.name using detail = public.err_ev('e_their_friends_full', jsonb_build_array(f.name));
  end if;
  insert into public.friends (owner, friend) values (c.id, f.id), (f.id, c.id) on conflict do nothing;
  delete from public.friend_requests where from_id = c.id and to_id = f.id;
  perform public.write_log(f.id, 'info', format('%s is now your friend.', c.name));
end $$;

create or replace function public.friend_cancel(p_to uuid) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  delete from public.friend_requests where from_id = c.id and to_id = p_to;
end $$;

-- Removing is one-sided in the sense that you don't need their consent; it ends the friendship for both.
create or replace function public.friend_remove(p_friend uuid) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  delete from public.friends where (owner = c.id and friend = p_friend) or (owner = p_friend and friend = c.id);
end $$;

create or replace function public.block_hero(p_name text) returns uuid
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); t public.characters;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into t from public.characters where lower(name) = lower(trim(p_name));
  if t.id is null then raise exception 'No hero is called %', trim(p_name) using detail = public.err_ev('e_no_hero_called', jsonb_build_array(trim(p_name))); end if;
  if t.id = c.id then raise exception 'You can''t block yourself' using detail = public.err_ev('e_block_self', '[]'::jsonb); end if;
  if (select count(*) from public.hero_blocks where owner = c.id) >= 500 then
    raise exception 'Your block list is full (500)' using detail = public.err_ev('e_block_list_full', '[]'::jsonb);
  end if;
  insert into public.hero_blocks (owner, blocked) values (c.id, t.id) on conflict do nothing;
  delete from public.friends where (owner = c.id and friend = t.id) or (owner = t.id and friend = c.id);
  delete from public.friend_requests where (from_id = c.id and to_id = t.id) or (from_id = t.id and to_id = c.id);
  delete from public.party_invites where character_id = c.id and invited_by = t.id;
  update public.trades set status = 'cancelled', closed_at = now()
   where status = 'open' and ((a = c.id and b = t.id) or (a = t.id and b = c.id));
  return t.id;
end $$;

create or replace function public.unblock_hero(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  delete from public.hero_blocks where owner = c.id and blocked = p_id;
end $$;

-- ------------------------------------------------------------------ blocks stop invites, trades, duels
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.party_invite(text)'::regprocedure,
$a$  if t.id = c.id then raise exception 'You are already in your own company'$a$,
$b$  if public.blocked_between(c.id, t.id) then raise exception 'You can''t contact % (blocked)', t.name using detail = public.err_ev('e_blocked_hero', jsonb_build_array(t.name)); end if;  /* v0197 blocks */
  if t.id = c.id then raise exception 'You are already in your own company'$b$);

select pg_temp.patch('public.trade_open(uuid)'::regprocedure,
$a$  if o.location is distinct from c.location then$a$,
$b$  if public.blocked_between(c.id, o.id) then raise exception 'You can''t contact % (blocked)', o.name using detail = public.err_ev('e_blocked_hero', jsonb_build_array(o.name)); end if;  /* v0197 blocks */
  if o.location is distinct from c.location then$b$);

select pg_temp.patch('public.pvp_challenge(uuid,integer)'::regprocedure,
$a$  if t.location is distinct from c.location then raise exception '% is not here'$a$,
$b$  if public.blocked_between(c.id, t.id) then raise exception 'You can''t contact % (blocked)', t.name using detail = public.err_ev('e_blocked_hero', jsonb_build_array(t.name)); end if;  /* v0197 blocks */
  if t.location is distinct from c.location then raise exception '% is not here'$b$);

select pg_temp.patch('public.guild_invite(uuid)'::regprocedure,
$a$  if exists (select 1 from public.guild_members where character_id = t.id) then raise exception '% is already in a guild'$a$,
$b$  if public.blocked_between(m.character_id, t.id) then raise exception 'You can''t contact % (blocked)', t.name using detail = public.err_ev('e_blocked_hero', jsonb_build_array(t.name)); end if;  /* v0197 blocks */
  if exists (select 1 from public.guild_members where character_id = t.id) then raise exception '% is already in a guild'$b$);

revoke execute on function public.blocked_between(uuid, uuid), public.friend_card(uuid) from public, anon, authenticated;
revoke execute on function public.friends_state(), public.friend_add(text), public.friend_answer(uuid, boolean),
  public.friend_cancel(uuid), public.friend_remove(uuid), public.block_hero(text), public.unblock_hero(uuid) from public, anon;
grant execute on function public.friends_state(), public.friend_add(text), public.friend_answer(uuid, boolean),
  public.friend_cancel(uuid), public.friend_remove(uuid), public.block_hero(text), public.unblock_hero(uuid) to authenticated;
