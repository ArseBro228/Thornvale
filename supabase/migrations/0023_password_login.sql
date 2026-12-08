-- v0.3.9: log in with a hero name or email plus a password.
--
-- Accounts are Supabase email + password accounts. A hero's name works as a
-- username: login_email() turns name + password into the account's email, but
-- only when the password is right, so nobody can look up another player's email.
-- Wrong passwords are counted per name (5 per 15 minutes).
-- Admins can set a new password for a player who forgot theirs (players can't
-- receive reset emails until the game has its own email sender).

create table if not exists public.login_attempts (
  id          bigint generated always as identity primary key,
  name_lower  text not null,
  at          timestamptz not null default now()
);
create index if not exists login_attempts_name_at on public.login_attempts (name_lower, at);
alter table public.login_attempts enable row level security;  -- no policies: invisible to players
revoke all on public.login_attempts from anon, authenticated;

-- Returns {"email": ...} when p_password is the password of the account that owns
-- hero p_name, {"error": ...} otherwise. Never raises, so failed tries are recorded.
create or replace function public.login_email(p_name text, p_password text) returns json
language plpgsql volatile security definer set search_path = public, extensions as $$
declare
  v_name   text := lower(trim(coalesce(p_name, '')));
  v_email  text;
  v_hash   text;
  v_wrong  constant json := json_build_object('error', 'Wrong name or password.');
begin
  if v_name = '' or length(v_name) > 64 or coalesce(p_password, '') = '' or length(p_password) > 72 then
    return v_wrong;
  end if;

  delete from public.login_attempts where at < now() - interval '1 hour';
  if (select count(*) from public.login_attempts
       where name_lower = v_name and at > now() - interval '15 minutes') >= 5 then
    return json_build_object('error',
      'Too many wrong passwords for this name. Wait 15 minutes, or log in with your email.');
  end if;

  select u.email, u.encrypted_password into v_email, v_hash
    from public.characters c join auth.users u on u.id = c.user_id
   where lower(c.name) = v_name
     and coalesce(u.is_anonymous, false) = false
     and u.deleted_at is null and (u.banned_until is null or u.banned_until < now());

  if v_email is null or coalesce(v_hash, '') = '' or crypt(p_password, v_hash) <> v_hash then
    insert into public.login_attempts (name_lower) values (v_name);
    return v_wrong;
  end if;

  delete from public.login_attempts where name_lower = v_name;
  return json_build_object('email', v_email);
end $$;

-- Admin tool: sets a new password for a hero's account (it must have an email).
-- Admins can't change another admin's password from here.
create or replace function public.admin_set_password(p_char uuid, p_password text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare who text; c public.characters; u auth.users;
begin
  who := public.admin_check();
  c := public.admin_target(p_char);
  if length(coalesce(p_password, '')) < 8 or length(p_password) > 72 then
    raise exception 'Password must be 8 to 72 characters';
  end if;
  select * into u from auth.users where id = c.user_id;
  if u.id is null or coalesce(u.is_anonymous, false) or coalesce(u.email, '') = '' then
    raise exception 'This hero is a guest: they must save their hero with an email and password first';
  end if;
  if u.id <> auth.uid() and exists (select 1 from public.admins a where a.user_id = u.id) then
    raise exception 'You cannot change another admin''s password';
  end if;
  update auth.users
     set encrypted_password = crypt(p_password, gen_salt('bf', 10)), updated_at = now()
   where id = u.id;
  delete from public.login_attempts where name_lower = lower(c.name);
  perform public.admin_note(who, c, 'password', 'set a new password');
  return json_build_object('ok', true);
end $$;

revoke execute on function public.login_email(text, text), public.admin_set_password(uuid, text) from public;
grant execute on function public.login_email(text, text) to anon, authenticated;
grant execute on function public.admin_set_password(uuid, text) to authenticated;
