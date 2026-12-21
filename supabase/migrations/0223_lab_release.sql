-- v0.31.3: the Test lab can be switched on on ANY server, the players' (release) one included.
--
-- 0222 refused the lab whenever a request came through the players' project, whatever the switch said. Arsen's
-- call (2026-12-21): admins on the release server get the same lab, with the same powers. So one lock is left,
-- and it is the one a person has to open on purpose, in SQL, on that database:
--     update public.lab_switch set enabled = true;      -- off again: set enabled = false
-- Everything else is as before: every lab function starts with lab_check() (an admin + the switch), a test hero
-- obeys every rule of the game, and only test heroes can be acted for, never a real player's hero.
--
-- On the players' server this means real players see the test heroes and can meet them: in a place, in chat, in
-- a trade, in a duel, in a siege. The lab screen says so in red there (lab_info().release).
-- Safe to run again.

-- ---- the switch is the only lock now -------------------------------------------------------------------------
create or replace function public.lab_on() returns boolean
language plpgsql stable security definer set search_path = public as $$
begin
  return coalesce((select enabled from public.lab_switch), false);
end $$;
revoke all on function public.lab_on() from public, anon, authenticated;

-- Is this request on the players' project? Only for the notice on the lab screen; it locks nothing.
create or replace function public.lab_release() returns boolean
language plpgsql stable security definer set search_path = public as $$
begin
  return coalesce(current_setting('request.jwt.claims', true), '') like '%xziudquvqhtipdupznku%'
      or coalesce(current_setting('request.headers', true), '') like '%xziudquvqhtipdupznku%';
end $$;
revoke all on function public.lab_release() from public, anon, authenticated;

create or replace function public.lab_check() returns text
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check();
begin
  if not public.lab_on() then
    raise exception 'The test lab is switched off on this server' using detail = public.err_ev('e_lab_off', '[]'::jsonb);
  end if;
  return who;
end $$;
revoke all on function public.lab_check() from public, anon, authenticated;

-- What the lab screen needs to open. `release` is true on the players' server.
create or replace function public.lab_info() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.characters;
begin
  if not public.is_admin() or not public.lab_on() then return jsonb_build_object('on', false); end if;
  select * into me from public.characters where user_id = auth.uid();
  return jsonb_build_object('on', true, 'release', public.lab_release(),
    'bots', (select count(*) from public.lab_bots), 'max_bots', (select max_bots from public.lab_switch),
    'me', case when me.id is null then null else jsonb_build_object('id', me.id, 'name', me.name, 'location', me.location,
            'city_spot', me.city_spot, 'side', me.side, 'level', me.level,
            'guild', (select guild_id from public.guild_members where character_id = me.id)) end);
end $$;
revoke all on function public.lab_info() from public, anon;
grant execute on function public.lab_info() to authenticated;

-- The names of the test heroes, for admins' own lists (the /watch page leaves them out of "new heroes").
-- Works with the lab switched off too, and tells a player nothing.
create or replace function public.lab_hero_names() returns text[]
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then return '{}'; end if;
  return coalesce((select array_agg(c.name) from public.lab_bots b join public.characters c on c.id = b.character_id), '{}');
end $$;
revoke all on function public.lab_hero_names() from public, anon;
grant execute on function public.lab_hero_names() to authenticated;

-- ---- Ukrainian for the v0.31.3 patch notes -------------------------------------------------------------------
with t(k, uk, src) as (values
  ('The test lab, on every server', 'Тестова лабораторія на кожному сервері', 'The test lab, on every server'),
  ('Behind the scenes: the team''s test lab now works on every server where the team switches it on.', 'За лаштунками: тестова лабораторія команди тепер працює на кожному сервері, де команда її вмикає.', 'Behind the scenes: the team''s test lab now works on every server where the team switches it on.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.31.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
