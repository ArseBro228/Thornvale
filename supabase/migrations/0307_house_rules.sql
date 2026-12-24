-- v0.39.9: House Rules. Who may read what, who may call what, and how often.
--
--  1. A hero's row belongs to its player (and to the admins); the same for the roster and the treasury of a guild.
--  2. A function is closed until somebody opens it: nothing is open to everybody by itself any more, and what visitors
--     without an account may call is a short list (visitor_functions). See docs/DEVELOPMENT.md, "Who may read, call and hear what".
--  3. A limit per account and minute for calls that change something and travel on their own (play() has had its own since 0221).
--  4. Contact with other heroes keeps a measure, letters follow the rules of the chat, and a letter can be reported.
--  5. Fights between heroes, settlements and sieges are announced by the server, on topics it guards; the list of who is
--     online comes from the server as well.
--  6. The login by name counts wrong passwords by name and address.
--  7. migration_log: which migrations this database has (docs/RELEASES.md).
--
-- Tabs that were open before keep working: what they listen to is still sent (the tables stay in supabase_realtime).
-- Safe to run again.
--
-- Off switches, by themselves:
--   the limit of 3:  update public.net_tune set val = 0 where key = 'direct_per_min';
--   the whole hook:  alter role authenticator reset pgrst.db_pre_request;  notify pgrst, 'reload config';

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------ 1. whose row is it

-- What players see of each other comes from functions (nearby, hero_look, friends_state, ...), which choose what they show.
drop policy if exists "players see heroes" on public.characters;
drop policy if exists "own hero or admin" on public.characters;
create policy "own hero or admin" on public.characters for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));

-- The rules of guild_chat and guild_requests look up the reader's own membership here, so that row has to stay readable.
drop policy if exists "rosters are public" on public.guild_members;
drop policy if exists "own membership or admin" on public.guild_members;
create policy "own membership or admin" on public.guild_members for select to authenticated
  using (character_id in (select id from public.characters where user_id = (select auth.uid())) or (select public.is_admin()));

drop policy if exists "guilds are public" on public.guilds;
drop policy if exists "own guild or admin" on public.guilds;
create policy "own guild or admin" on public.guilds for select to authenticated
  using (id in (select m.guild_id from public.guild_members m join public.characters c on c.id = m.character_id where c.user_id = (select auth.uid()))
         or (select public.is_admin()));

-- The works of a city: everybody sees the buildings, its guild sees what it can pay.
select pg_temp.patch('public.city_works(bigint)', $a$e public.land_economy; me uuid := (select id from public.characters where user_id = auth.uid() limit 1);
begin$a$, $b$e public.land_economy; me uuid := (select id from public.characters where user_id = auth.uid() limit 1); ours boolean;   /* v0399 */
begin$b$);
select pg_temp.patch('public.city_works(bigint)', $a$  e := public.economy_tick(s.region);$a$, $b$  ours := exists (select 1 from public.guild_members where character_id = me and guild_id = s.guild_id);
  e := public.economy_tick(s.region);$b$);
select pg_temp.patch('public.city_works(bigint)', $a$'treasury', (select treasury from public.guilds where id = s.guild_id),$a$,
  $b$'treasury', case when ours then (select treasury from public.guilds where id = s.guild_id) else 0 end,$b$);
select pg_temp.patch('public.city_works(bigint)', $a$jsonb_object_agg(r.key, coalesce(g.qty, 0))$a$, $b$jsonb_object_agg(r.key, case when ours then coalesce(g.qty, 0) else 0 end)$b$);

-- ------------------------------------------------------------------ 3. how often

insert into public.net_tune (key, val, note) values
  ('direct_per_min', 300, 'Most calls that change something and travel on their own (not in play()) one account may send in a minute. 0 = no limit')
on conflict (key) do nothing;

-- One row per account, written with every such call: no write-ahead log for it, and nothing is lost when a crash empties it.
create unlogged table if not exists public.call_counts (
  user_id uuid primary key,
  win timestamptz not null default now(),
  n int not null default 1
) with (fillfactor = 50);
alter table public.call_counts enable row level security;     -- no policy: only the function below
revoke all on public.call_counts from public, anon, authenticated;

-- Counts one call. A counter in trouble counts nothing; it never stands in the way of the call.
create or replace function public.call_count() returns void
language plpgsql security definer set search_path = '' set lock_timeout = '1s' as $$
declare u uuid; lim int; k int;
begin
  begin
    if current_setting('transaction_read_only') = 'on' then return; end if;
    u := coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''), nullif(current_setting('request.jwt.claims', true), '')::json ->> 'sub')::uuid;
    if u is null then return; end if;
    select val::int into lim from public.net_tune where key = 'direct_per_min';
    if coalesce(lim, 0) <= 0 then return; end if;
    insert into public.call_counts as s (user_id) values (u)
    on conflict (user_id) do update set
      n = case when s.win > now() - interval '60 seconds' then s.n + 1 else 1 end,
      win = case when s.win > now() - interval '60 seconds' then s.win else now() end
    returning n into k;
  exception when others then return;
  end;
  if k > lim then
    raise exception 'Too many requests. Wait a moment.' using detail = public.err_ev('e_play_rate', '[]'::jsonb);
  end if;
end $$;

-- As in 0304, and then the call is counted. In that order: the queue lets one request of an account through at a time, so
-- nobody waits for a row of the counter.
create or replace function public.before_request() returns void
language plpgsql security definer set search_path = '' as $$
declare f text := substring(current_setting('request.path', true) from '/rpc/([^/]+)$');
begin
  if f is null or f = 'play' then return; end if;
  if f <> 'sync' then
    if f like '%\_state' or f like 'admin\_%' or f like 'lab\_%' then return; end if;
    if exists (select 1 from public.play_rules r where r.fn = f and r.kind = 'read') then return; end if;
    if exists (select 1 from pg_catalog.pg_proc p where p.proname = f and p.pronamespace = 'public'::regnamespace)
       and not exists (select 1 from pg_catalog.pg_proc p where p.proname = f and p.pronamespace = 'public'::regnamespace and p.provolatile = 'v') then return; end if;
  end if;
  perform public.account_queue();
  perform public.call_count();         /* v0399 */
exception
  when raise_exception then raise;      -- "still running", "too many": the player's own answer
  when others then return;              -- the game must not stop because of its queue
end $$;

-- ------------------------------------------------------------------ 4. contact, letters, reports

-- Who turned to whom, how often, in the last ten minutes. Short-lived like the counter above.
create unlogged table if not exists public.contacts (
  from_id uuid not null,
  to_id uuid not null,
  kind text not null,
  at timestamptz not null default now(),
  n int not null default 1,
  primary key (from_id, to_id, kind)
);
alter table public.contacts enable row level security;     -- no policy: only the function below
revoke all on public.contacts from public, anon, authenticated;

-- A hero turns to another one (friend, party, guild, trade, duel). True when it is worth a line in the other's log: once for
-- each kind in ten minutes. The request itself is made every time, until it is too often: a dozen of one kind to one hero, or sixty in all.
create or replace function public.contact_gate(p_from uuid, p_to uuid, p_name text, p_kind text) returns boolean
language plpgsql security definer set search_path = public as $$
declare k int; everybody int;
begin
  insert into public.contacts as s (from_id, to_id, kind) values (p_from, p_to, p_kind)
  on conflict (from_id, to_id, kind) do update set
    n = case when s.at > now() - interval '10 minutes' then s.n + 1 else 1 end,
    at = case when s.at > now() - interval '10 minutes' then s.at else now() end
  returning n into k;
  if k > 12 then
    raise exception 'You have asked % often enough for now. Try again in a few minutes', p_name using detail = public.err_ev('e_contact_often', jsonb_build_array(p_name));
  end if;
  select sum(n) into everybody from public.contacts where from_id = p_from and at > now() - interval '10 minutes';
  if everybody > 60 then
    raise exception 'You have asked many heroes in a short time. Try again in a few minutes' using detail = public.err_ev('e_contact_many', '[]'::jsonb);
  end if;
  return k = 1;
end $$;

select pg_temp.patch('public.friend_add(text)', $a$  perform public.write_log(t.id, 'info', format('%s wants to be your friend. Answer in the Friends tab.', c.name));$a$,
  $b$  if public.contact_gate(c.id, t.id, t.name, 'friend') then  /* v0399 */
    perform public.write_log(t.id, 'info', format('%s wants to be your friend. Answer in the Friends tab.', c.name));
  end if;$b$);
select pg_temp.patch('public.party_invite(text)', $a$  perform public.write_log(t.id, 'info', format('%s invites you to their party. Answer in the Party panel on the Adventure tab.', c.name));$a$,
  $b$  if public.contact_gate(c.id, t.id, t.name, 'party') then  /* v0399 */
    perform public.write_log(t.id, 'info', format('%s invites you to their party. Answer in the Party panel on the Adventure tab.', c.name));
  end if;$b$);
select pg_temp.patch('public.trade_open(uuid)', $a$  perform public.write_log(o.id, 'info', format('%s wants to trade with you (Heroes here).', c.name));$a$,
  $b$  if public.contact_gate(c.id, o.id, o.name, 'trade') then  /* v0399 */
    perform public.write_log(o.id, 'info', format('%s wants to trade with you (Heroes here).', c.name));
  end if;$b$);
select pg_temp.patch('public.guild_invite(uuid)', $a$  perform public.write_log(t.id, 'info', format('%s invites you to join %s. Answer under "Heroes here" on the Adventure tab.',
    me, (select name from public.guilds where id = m.guild_id)));
  perform public.guild_note(m.guild_id, format('%s invited %s to the guild.', me, t.name));$a$,
  $b$  if public.contact_gate(m.character_id, t.id, t.name, 'guild') then  /* v0399 */
    perform public.write_log(t.id, 'info', format('%s invites you to join %s. Answer under "Heroes here" on the Adventure tab.',
      me, (select name from public.guilds where id = m.guild_id)));
    perform public.guild_note(m.guild_id, format('%s invited %s to the guild.', me, t.name));
  end if;$b$);
select pg_temp.patch('public.pvp_challenge(uuid, integer)', $a$  perform public.write_log(t.id, 'info', case when cardinality(b) > 1 then$a$,
  $b$  if not public.contact_gate(c.id, t.id, t.name, 'duel') then return new_id; end if;  /* v0399 */
  perform public.write_log(t.id, 'info', case when cardinality(b) > 1 then$b$);

-- A letter is something said: the rules of the chat hold for its words. A parcel without words may always travel.
select pg_temp.patch('public.mail_send_v0206(text, text, text, text, bigint[], jsonb, integer)', $a$  if (select count(*) from public.mail where from_id = c.id and sent_at$a$,
  $b$  if subj <> '' or body <> '' then  /* v0399 */
    perform public.chat_gate(c, 'mail');
    subj := public.chat_clean(subj); body := public.chat_clean(body);
  end if;
  if (select count(*) from public.mail where from_id = c.id and sent_at$b$);

alter table public.chat_reports drop constraint if exists chat_reports_channel_check;
alter table public.chat_reports add constraint chat_reports_channel_check check (channel in ('global', 'guild', 'party', 'place', 'book', 'mail'));
select pg_temp.patch('public.report_chat(text, bigint, text)', $a$('global', 'guild', 'party', 'place', 'book') then  /* v0389 */$a$, $b$('global', 'guild', 'party', 'place', 'book', 'mail') then  /* v0399 */$b$);
select pg_temp.patch('public.report_chat(text, bigint, text)', $a$public.lets_in(h.owner_id, h.door, c.id);
  end if;$a$, $b$public.lets_in(h.owner_id, h.door, c.id);
  elsif p_channel = 'mail' then  -- only whoever received it, and only one with words in it
    select m.from_id as character_id, m.from_name as author, concat_ws(E'\n', nullif(m.subject, ''), nullif(m.body, '')) as body, m.sent_at as created_at, 'player'::text as kind into r
      from public.mail m where m.id = p_id and m.to_id = c.id and m.arrives_at <= now() and not m.returned and (m.subject <> '' or m.body <> '');
  end if;$b$);
-- An admin takes the words out of a reported letter. What came with it stays: it belongs to whoever received it.
select pg_temp.patch('public.admin_mod_delete(text, bigint)', $a$from public.home_book where id = p_id;  /* v0373 */$a$, $b$from public.home_book where id = p_id;  /* v0373 */
  elsif p_channel = 'mail' then select from_id as character_id, from_name as author, concat_ws(E'\n', nullif(subject, ''), nullif(body, '')) as body into r from public.mail where id = p_id;  /* v0399 */$b$);
select pg_temp.patch('public.chat_drop(text, bigint[])', $a$    delete from public.home_book where id = any(p_ids);
    get diagnostics n = row_count;$a$, $b$    delete from public.home_book where id = any(p_ids);
    get diagnostics n = row_count;
  elsif p_channel = 'mail' then  /* v0399 */
    update public.mail set subject = '', body = '' where id = any(p_ids);
    get diagnostics n = row_count;$b$);

-- ------------------------------------------------------------------ 5. news from the server only

-- tv:pvp:<fight> for whoever may look at that fight (the same rule as pvp_state), tv:settlements and tv:sieges for every player.
select pg_temp.patch('public.rt_can_listen(text)', $a$  if p_topic = 'tv:world' then return true; end if;$a$,
  $b$  if p_topic in ('tv:world', 'tv:settlements', 'tv:sieges') then return true; end if;  /* v0399 */
  if p_topic ~ '^tv:pvp:\d{1,18}$' then
    return exists (select 1 from public.pvp_fights p, public.characters c
                    where p.id = substr(p_topic, 8)::bigint and p.live and c.user_id = uid
                      and (c.id = any(p.side_a || p.side_b) or p.location = c.location
                           or (p.siege_id is not null and exists (select 1 from public.zones z where z.id = c.location and z.region = p.location))));
  end if;$b$);
select pg_temp.patch('public.poke_trg()', $a$    if tg_op = 'INSERT' or new.status is distinct from old.status or new.seq is distinct from old.seq then$a$,
  $b$    if tg_op = 'UPDATE' and new.live and (new.status is distinct from old.status or new.seq is distinct from old.seq) then
      perform public.rt_send('tv:pvp:' || new.id, 'move', jsonb_build_object('seq', new.seq));   /* v0399 */
    end if;
    if tg_op = 'INSERT' or new.status is distinct from old.status or new.seq is distinct from old.seq then$b$);

-- "Something about the settlements (the sieges) is new": once per request, however many rows it touched. Whoever has the panel open asks again.
create or replace function public.rt_lands_trg() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'sieges' then
    if coalesce(current_setting('tv.told_sieges', true), '') = '1' then return null; end if;
    perform set_config('tv.told_sieges', '1', true);
  else
    if coalesce(current_setting('tv.told_settlements', true), '') = '1' then return null; end if;
    perform set_config('tv.told_settlements', '1', true);
  end if;
  perform public.rt_send('tv:' || tg_table_name, 'news', '{}'::jsonb);
  return null;
exception when others then return null;   -- news must never stop what it tells of
end $$;
do $$
declare t text;
begin
  foreach t in array array['settlements', 'sieges'] loop
    execute format('drop trigger if exists zz_news on public.%I', t);
    execute format('drop trigger if exists zz_news_upd on public.%I', t);
    execute format('create trigger zz_news after insert or delete on public.%I for each row execute function public.rt_lands_trg()', t);
    execute format('create trigger zz_news_upd after update on public.%I for each row when (old.* is distinct from new.*) execute function public.rt_lands_trg()', t);
  end loop;
end $$;

select public.play_gucs_refresh();     -- the two settings above belong to one call of a batch

-- Who is online: everybody whose game asked for something in the last minutes (play_state.win moves on with the first request of
-- each minute, and an open game has a heartbeat every half a minute), and the heroes the server keeps alive itself.
-- characters.seen_at is another thing: when a hero was last out among the others, which decides who can be attacked.
create or replace function public.online_now() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(o.name order by o.name) from (
    select c.name from public.play_state s join public.characters c on c.user_id = s.user_id
     where s.win > now() - interval '4 minutes' and (c.banned_until is null or c.banned_until < now())
    union
    select c.name from public.lab_bots b join public.characters c on c.id = b.character_id
     where b.live is not null and c.seen_at > now() - interval '6 minutes') o), '[]'::jsonb);
end $$;

-- ------------------------------------------------------------------ 6. the login by name

alter table public.login_attempts add column if not exists addr text;
create index if not exists login_attempts_addr on public.login_attempts (addr, at) where addr is not null;
-- Where an account has logged in by name before. Addresses are kept only as a keyed hash.
create table if not exists public.login_places (
  user_id uuid not null references auth.users(id) on delete cascade,
  addr text not null,
  at timestamptz not null default now(),
  primary key (user_id, addr)
);
alter table public.login_places enable row level security;     -- no policy: only the function below
revoke all on public.login_places from public, anon, authenticated;

-- The caller's address as a keyed hash, or null when the server is not told one. Cloudflare, in front of the hosted projects, writes
-- cf-connecting-ip itself; x-forwarded-for is what Supabase documents (its first entry). An IPv6 line has a whole /64 to itself.
create or replace function public.caller_place() returns text
language plpgsql stable security definer set search_path = public, extensions as $$
declare h json := nullif(current_setting('request.headers', true), '')::json; ip inet;
begin
  ip := trim(coalesce(nullif(h ->> 'cf-connecting-ip', ''), split_part(h ->> 'x-forwarded-for', ',', 1)))::inet;
  if ip is null then return null; end if;
  if family(ip) = 6 then ip := network(set_masklen(ip, 64)); end if;
  return encode(hmac(convert_to(host(ip), 'UTF8'), public.rng_key('srv|login'), 'sha256'), 'hex');
exception when others then return null;
end $$;

-- Wrong passwords in 15 minutes: five for a name from one address, thirty from one address, thirty for a name from everywhere.
-- An address from which the account has logged in before answers only for its own five: the player's own connection keeps working.
-- Without an address everybody counts as one, as before this version.
create or replace function public.login_email(p_name text, p_password text) returns json
language plpgsql security definer set search_path = public, extensions set lock_timeout = '3s' as $$
declare
  v_name  text := lower(trim(coalesce(p_name, '')));
  v_addr  text := public.caller_place();
  v_id    uuid;
  v_email text;
  v_hash  text;
  v_home  boolean := false;
  n_name int; n_here int; n_addr int;
  v_wrong constant json := json_build_object('error', 'Wrong name or password.');
  v_many  constant json := json_build_object('error', 'Too many wrong passwords for this name. Wait 15 minutes, or log in with your email.');
begin
  if v_name = '' or length(v_name) > 64 or coalesce(p_password, '') = '' or length(p_password) > 72 then
    return v_wrong;
  end if;
  -- One try at a time for a name, and for an address, so that the count is exact.
  begin
    perform pg_advisory_xact_lock(hashtextextended('login:' || v_name, 0));
    if v_addr is not null then perform pg_advisory_xact_lock(hashtextextended('login@' || v_addr, 0)); end if;
  exception when lock_not_available then return v_many;
  end;

  delete from public.login_attempts where at < now() - interval '1 hour';
  select u.id, u.email, u.encrypted_password into v_id, v_email, v_hash
    from public.characters c join auth.users u on u.id = c.user_id
   where lower(c.name) = v_name
     and coalesce(u.is_anonymous, false) = false
     and u.deleted_at is null and (u.banned_until is null or u.banned_until < now());
  v_home := v_addr is not null and exists (select 1 from public.login_places where user_id = v_id and addr = v_addr);
  select count(*), count(*) filter (where addr is not distinct from v_addr) into n_name, n_here
    from public.login_attempts where name_lower = v_name and at > now() - interval '15 minutes';
  if n_here >= 5 then return v_many; end if;
  if not v_home then
    select count(*) into n_addr from public.login_attempts where addr = v_addr and at > now() - interval '15 minutes';
    if n_name >= 30 or n_addr >= 30 then return v_many; end if;
  end if;

  if v_email is null or coalesce(v_hash, '') = '' or crypt(p_password, v_hash) <> v_hash then
    insert into public.login_attempts (name_lower, addr) values (v_name, v_addr);
    return v_wrong;
  end if;

  delete from public.login_attempts where name_lower = v_name and addr is not distinct from v_addr;
  if v_addr is not null then
    insert into public.login_places as p (user_id, addr) values (v_id, v_addr)
    on conflict (user_id, addr) do update set at = now() where p.at < now() - interval '1 day';
    delete from public.login_places where user_id = v_id and at < now() - interval '180 days';
  end if;
  return json_build_object('email', v_email);
end $$;

-- What 3 and 4 leave behind goes with the other short-lived rows, every minute.
select pg_temp.patch('public.minute_sweep()', $a$  perform public.play_gucs_refresh();$a$, $b$  delete from public.call_counts where win < now() - interval '1 hour';   /* v0399 */
  delete from public.contacts where at < now() - interval '1 hour';
  perform public.play_gucs_refresh();$b$);

-- ------------------------------------------------------------------ 7. which migrations this database has

create table if not exists public.migration_log (
  name text primary key,
  md5 text not null,
  applied_at timestamptz not null default now()
);
alter table public.migration_log enable row level security;     -- no policy: for the owner's eyes
revoke all on public.migration_log from public, anon, authenticated;
comment on table public.migration_log is 'Files of supabase/migrations this database has. Written by scripts/release-bundle.mjs; see docs/RELEASES.md';
-- LOG
insert into public.migration_log (name, md5) values
  ('0001_stage1.sql', 'dc96330579dc6a7402fd7c05c4785911'),
  ('0002_content.sql', '26700f00677a1057b77d0a0981716d55'),
  ('0003_grants.sql', 'a4796d7a7f943daceb3528bd52a414bd'),
  ('0004_perks_autobattle.sql', 'fcb23ffd3a28a8b82fdcc06cd966e056'),
  ('0005_turn_combat.sql', '19b7e55ec92c80c862143b0a9b8e1f12'),
  ('0006_travel_bosses_offline.sql', '0b8c9a5324243413a0e3a1fe15a81e8c'),
  ('0007_skills_items_balance.sql', '4e18b12b81750ac880704c51f9f560ff'),
  ('0008_admin.sql', '908ed36eca5fd6f6fbc46c29523597d4'),
  ('0009_inventory.sql', 'ee826fd427f59a4e599c18b066f5e64b'),
  ('0010_skills_mana.sql', '34dadd23598135420fd7f4a8762a5645'),
  ('0011_skill_fix.sql', '9d55de3295fb24175ab2be954af4a451'),
  ('0012_level_40.sql', 'a0374ac4c0ee6d25f3e1feb8af39b4bd'),
  ('0013_hp_overflow_fix.sql', 'a604bb9bf1a24783ab7ec272ff04705b'),
  ('0014_skill_tree.sql', '5db489f88917dda232631d023dc55336'),
  ('0015_rarity_tiers.sql', '4566ab1245aa6d0224bdabb5dd28119e'),
  ('0016_city.sql', '10cd303392ee0e66974907956f18782d'),
  ('0017_damage_types_parties.sql', 'b2fb7e63f934d9bf0808f46422f9b459'),
  ('0018_belt_gear.sql', '81607e5b21d74153dcfe1d2fecee6d8b'),
  ('0019_companions.sql', 'd3abd08e348e3e18acdce14250e84529'),
  ('0020_upgrade_no_cap.sql', '4ceac61a6cec64e24fa34e40c3d9d8ad'),
  ('0021_city_travel_classes.sql', '7d8eaefcd8f2c89dc4a48fa29e9abd6c'),
  ('0022_phys_res_crown.sql', '2e3f58e08537c379e0e883108b149e4b'),
  ('0023_password_login.sql', '10c7d61f1c66131f47cb2331349a5723'),
  ('0024_mana_persist.sql', 'a40d910ec6866d8299ee8d9624f2a8b1'),
  ('0025_world_map.sql', 'ed6aa8f12b44942430ddbd7d869537fe'),
  ('0026_land_owners.sql', 'cb18e626ab4fe76ea11a60e9c851ee13'),
  ('0027_sealed_lands.sql', '6a63ae11c9f3dbc2d7c0295368cb89bc'),
  ('0028_guilds.sql', 'd128e6e3ce8d5d986dbeb7a786a2c0b1'),
  ('0029_sieges.sql', '193439bd613af256c18cc0bf86eeb341'),
  ('0030_settlements.sql', 'fdfc2afa3c6a894f77ba5c70d3ee5a11'),
  ('0031_mana_potions.sql', '7ce2e84311ce32623ecc510180acb32d'),
  ('0032_big_world.sql', 'ff941c5cd7744bb12bb42c58838c1221'),
  ('0033_provinces.sql', '76ac8cd5404d9252baf5794092b5be82'),
  ('0034_rings.sql', '7fc6f0585184a56f3b8473e04badf78f'),
  ('0035_open_sea.sql', '0613b32ecef45b33b0770a3ea3637ad5'),
  ('0036_horses.sql', '6b67331f95d825c9427eee50ff7293dc'),
  ('0037_mount_slot.sql', '729f515536306bac317f99888f245c2e'),
  ('0038_paperdoll.sql', '5c01272cfdafe5729cff691a27aadce5'),
  ('0039_weapon_classes.sql', '102f352cc752c96ec68c8c58bd554c35'),
  ('0040_range_combat.sql', 'e8a682eeea21d2fdb52e8077e8216f60'),
  ('0041_mount_training.sql', '4a9008fa0c3c050010f98f356b244e75'),
  ('0042_routes_ambushes.sql', '42a6c5213defd4de36b563cddb74e246'),
  ('0043_settlement_places.sql', 'afe473be8dd0c98477b95ee3eecc6bb3'),
  ('0044_gathering_crafting.sql', 'db42549faa4fb16c969bb1f389e5c319'),
  ('0045_proficiencies.sql', 'c3b4236092882b4669c8281e1513e340'),
  ('0046_faster_horses.sql', '8053d7ac71109ca8f3003deb700f06b8'),
  ('0047_consumables.sql', '22720be5d9dc3fce882d8b4f7faaf087'),
  ('0048_settlement_economy.sql', 'dab9eec2aa9b6286a911284d566b4311'),
  ('0049_social_pvp.sql', 'a6182524dbdbb56a1fed928c591aabe0'),
  ('0050_essence.sql', '9263dc7c740270c4d98998f2dc4a7676'),
  ('0051_enchanting.sql', '15ba84c49490be906c142b3b3092e89b'),
  ('0052_alchemy.sql', 'a311c8ac79839ed1a4e87282e4730fe1'),
  ('0053_runes.sql', '72c9ac555c48648a9679cc73c609b169'),
  ('0054_economy_food_fix.sql', 'f524ffa18b87463c2d51f7d6b17e1098'),
  ('0055_city_facilities.sql', '66b670114fe5f497066be40a4fcf8e52'),
  ('0056_admin_tools.sql', 'df3e3cc2b8314aca89917c6167783890'),
  ('0057_longer_roads.sql', 'ab4381de2f710ec89a9b2a2096bf8f2b'),
  ('0058_tavern_companions.sql', 'a676adb51fbd71e65c2e0adee7427f10'),
  ('0059_skill_rework.sql', 'f91589cd450aa75c7b78ee177e06b437'),
  ('0060_chat_channels.sql', 'c1b65db8815698158b7c9d4fe8c9a030'),
  ('0061_junk_dealer.sql', 'd954b940b71179753566da9d20bb95fd'),
  ('0062_classless.sql', 'dbafb8b4c453d1a2cae85ff8cfa4cd53'),
  ('0063_priest_monk.sql', '1650cef1eaa7ecca26e338aa9c23bee6'),
  ('0064_shield_spikes.sql', '90c44eee275423950f1845470be4806b'),
  ('0065_quiver.sql', '8219f71906e9b2211867c1395a7465cf'),
  ('0066_prices_curses.sql', '7a3fbb1699a5e776b460ced8aaba557d'),
  ('0067_rarity_shift.sql', 'a159173d222e50f83cc140ea7515b961'),
  ('0068_guild_system_chat.sql', '7ca5da02ae9b0c9532a48e715ee7098b'),
  ('0069_turn_timer.sql', 'bb478ac7806eb0eec05f35af9cf6d968'),
  ('0070_workshops.sql', 'a4d9671d0bafa3971c584f4282062da9'),
  ('0071_sync_time_budget.sql', 'bf8bf2a89b55e82064cd9237b38f0e00'),
  ('0072_prices_up.sql', 'ee1c465ad18f3068cf97e9a999d2bf20'),
  ('0073_dismantle.sql', '839c60b4f88db1b4b5455caa9fbab6da'),
  ('0074_auto_dismantle.sql', '09505eb7ef33ad2e9d422cf161f15143'),
  ('0075_ground_items.sql', '4da4fd215afe9f68fb15d5d2f3e926da'),
  ('0076_craft_backpacks.sql', '26295a6f38dcb89e2ba9aa0a9797db38'),
  ('0077_monk_knuckles.sql', 'bcaaa73fc18a3e9e99699534b99110ab'),
  ('0078_prof_combat.sql', 'fe139b39389c69e671e16a709bf57990'),
  ('0079_skills_only_hands.sql', '184405d142429c7fc59f71538041ba87'),
  ('0080_tool_slots.sql', 'f21e7f8e56cc9bad0919a76e830eb977'),
  ('0081_more_craftables.sql', '9591c952849a9a3830cc07ff5a95d688'),
  ('0082_junk_auctions.sql', '14a6f46a5ac1be985d65e022af247ff6'),
  ('0083_join_fight.sql', 'd84221bd96078b6961e8dc03caf21dfc'),
  ('0084_auto_sessions.sql', 'd1a42aa13d73f4acc9c3790743f5b0e8'),
  ('0085_market_filters_cron.sql', 'f74c283d673c83b55b96506e19db322c'),
  ('0086_auto_dismantle_always.sql', '783991903bfd661c198e8dfac5e85f7f'),
  ('0087_dismantle_no_prof.sql', 'e4248bb237232aaafece5927d10e258f'),
  ('0088_boss_skills.sql', 'b5238a6e92e6576f73fa49859b180dc6'),
  ('0089_monster_kits.sql', 'e2534b35135aa96010b9ee1d40f196d9'),
  ('0090_attributes.sql', '403c09b9dfd30e1f8e18abfa7c8bb7f4'),
  ('0091_monster_tuning.sql', '0fb2ee01aaab063fbde973610e834a1d'),
  ('0092_class_ladder.sql', 'f0f8e158a279712c830e0bd14c1ebdf2'),
  ('0093_weapon_range.sql', '012161ac475ac47f8c3f246ce050f355'),
  ('0094_enchantments.sql', 'a048857138510560434e5b989e34fc82'),
  ('0095_economy.sql', 'ce5b4e5e62ac51f0d8375534575bba0f'),
  ('0096_more_specializations.sql', 'e45787135fefecf6a90a606b57aa3135'),
  ('0097_auto_gathering.sql', '84ee971b6c1ab5898f96db90ad19dee7'),
  ('0098_resource_capacity.sql', 'ae3f9d968e565ca2be876f1a47cfcc2e'),
  ('0099_fast_catchup.sql', '3ab345fa6aff21ff20d8785cff53f7e5'),
  ('0100_live_pvp.sql', 'd44130503d8429010e3999ce873c8cce'),
  ('0101_polish.sql', '8e00b70d16a4ef7d196d146854efca50'),
  ('0102_jewelry_workshop.sql', 'ff3e015765e8e02421e6ec430151341b'),
  ('0103_material_auctions.sql', 'aa335896ba973d4123ab3f11ba3cb7a4'),
  ('0104_named_items.sql', '09b8218c2a0901207e0a6d78503eec13'),
  ('0105_bounties_fallen.sql', '1eb2480b68d38bf349b3b1c06b3e809a'),
  ('0106_monster_packs.sql', '4e2f48c0d06279fe719f7eefd97f2114'),
  ('0107_masters_stats.sql', '8481a999e4208ccb2ffbae02850c29b6'),
  ('0108_crafting_rework.sql', 'c6efafc4de7d2fe09b8559f8408e9de1'),
  ('0109_craft_batch.sql', '0158151cdc80af25d8c2149d292a3369'),
  ('0110_craft_aim.sql', 'ce4bf677e026e82081cf2c32a3f0ea8e'),
  ('0111_craft_aim_cost.sql', '51dad07f5e672ab09804261b57b218dd'),
  ('0112_item_quality.sql', '153516acf33854ae6dbb726a01b88c81'),
  ('0113_siege_battle.sql', 'fdc5e06c708441f9913a322bc62baaf0'),
  ('0114_group_auto.sql', 'b3f2565c3f99ce35bd98c650b956f489'),
  ('0115_siege_live_battle.sql', '82bcdbf1ca67b73f4e6b4b7995e7e8da'),
  ('0116_city_building.sql', '1d12c4773dd250f29afe1c2e39dfb2e1'),
  ('0117_class_mechanics.sql', 'db0c709a6bc4e56a9ba56907ecaf9653'),
  ('0118_new_classes.sql', '038d209363b1d4c9423c4b8dbd8da64e'),
  ('0119_balance_pass.sql', 'eb910445c08b23854fccfd4625004598'),
  ('0120_junk_and_dismantle.sql', '3d03f045cb168ac01d688db9d80346ec'),
  ('0121_summons.sql', '9be0728aa7841bf18a341e57a562cee2'),
  ('0122_log_tail.sql', '06eacd2e10547bf9331b9ebfb9381dcc'),
  ('0123_text_codes.sql', '557c1954df124f8b845597a628a2f324'),
  ('0124_lighter_catchup.sql', 'bf5be9b33fecd439747d7e9fe841384f'),
  ('0125_auto_salvage_explain.sql', '2374811f5a325cd9c6c419ada247f3a0'),
  ('0126_unique_loot.sql', '310597901feb81349c7598edb185cfe5'),
  ('0127_thornweb.sql', '077983299fe856e90d47d543753b4a04'),
  ('0128_skill_sigils.sql', 'ebf2cb939fe6c5d9721074cb3439d225'),
  ('0129_no_caps.sql', '3847d7bd6a97877a8c7eb00745abe6d9'),
  ('0130_rule_keystones.sql', '7c10f33644f7eae62b0b5b4500a26454'),
  ('0131_localization.sql', '726d1891cd281df674edba6577cbae01'),
  ('0132_localization_more.sql', '1682099628657247f6b79fbf1fcc6394'),
  ('0133_journal_text.sql', '4205453362a493110375456ff85cd77b'),
  ('0134_races.sql', '762f4861a1076420a3fb5853c8d46215'),
  ('0135_friends.sql', 'd2d951d0c1d79236b9eb6a8369a31072'),
  ('0136_mail.sql', 'f15b2d65b70c649b30738931cd4af984'),
  ('0137_kingdoms.sql', '0ca456a40fe337656786aced8eba4473'),
  ('0138_chat_moderation.sql', '7f2b3254d36e4242b46249b955a6579d'),
  ('0139_auction_scopes.sql', '79fbb6267a2a12eb83bc8202a5b236d2'),
  ('0140_kingdom_map.sql', 'ce9997731339de5554b905219d8d553c'),
  ('0141_kingdom_lands.sql', 'd5154a4bb2b3ae17de4ba66d02eb7335'),
  ('0142_open_pvp.sql', 'ab0a986c58c194af7cbad70daf52a413'),
  ('0143_kingdom_wars.sql', '47faababfc544dadc40050d4457298d5'),
  ('0144_story_start.sql', '227eb98ea5bdbb6abee25f6c5f804af7'),
  ('0145_story_part2.sql', '0d3d8a7ddf66bd235047f86517058e95'),
  ('0146_side_perks.sql', '0bda0a35c4ab72b0db8356de793b41e7'),
  ('0147_level_70.sql', 'fdb317630a6118c5bf7dbe189cb6b362'),
  ('0148_start_polish.sql', 'd63e998f98a7dd74bd157936b0d85daa'),
  ('0149_tree_70.sql', 'b10101d0708729abce30cf5e467c01a3'),
  ('0150_continents.sql', '4146be1235c4192fb110725185c1d79d'),
  ('0151_balance_70.sql', 'b7aa68832448cb0951e69d96368c1e15'),
  ('0152_fishing.sql', '6cb0ca8543df820153ee0e373eb8a355'),
  ('0153_cooking.sql', 'a3429a1726810eaa0d64cf68dad27919'),
  ('0154_regional_food.sql', '4627fc6cbe1425e3592654298430381a'),
  ('0155_l10n_70.sql', 'bce263b9fd6c6fbd5b8ff04177fe63c5'),
  ('0156_l10n_varrowmere.sql', '5413bf777800c9499177ccfb6c8d47b9'),
  ('0157_l10n_kharzul.sql', 'cffc077462d37dd2d4c9e70b240f4ba8'),
  ('0158_l10n_cradle.sql', '0ac2cb54f06af4b6d140429c9b99a7c8'),
  ('0159_content_revs.sql', '99ffe2a0cf060bcd8a89ab8bca66ea77'),
  ('0160_combat_tempo.sql', '0166467fca17c6ac36d0bf8496bbae31'),
  ('0161_monster_intents.sql', '803b84d3664cd986b34815ed9f1cd9c5'),
  ('0162_early_ease.sql', '0c62cbff8ad67f964e6607ca2e7527c1'),
  ('0163_opening_story.sql', 'f1abd6887910c9b653d9e4aafed413df'),
  ('0164_easy_start.sql', 'd90972864a5e65fc62bda4e15726356f'),
  ('0165_dungeons.sql', '5120f90cf30c7acf7e810521f9fc468e'),
  ('0166_resource_sites.sql', '8b9d882a6212fe4cb678875992e76166'),
  ('0167_l10n_dungeons_sites.sql', '263d90314b15a9b0355af85e356b90c7'),
  ('0168_l10n_announcements.sql', 'd9cb2b22d5822c16950ac396b751b5c6'),
  ('0169_isle_story.sql', '57078fa53a7556507ea902ab93a40ab2'),
  ('0170_l10n_paged.sql', 'bf8ce2d7f56df5c663f5623c25910f47'),
  ('0171_l10n_phone_ui.sql', 'f0018ef25318e2fd78a73894bad40d92'),
  ('0172_auto_fast_forward.sql', 'c0a12971a2d2c7f1aa7e7769120327e8'),
  ('0173_monster_variants.sql', 'b6fbb2b32090e5652f1b7a178137f89c'),
  ('0174_test_pass_fixes.sql', '9a30d39809f260a19090d6f4390e5ce7'),
  ('0175_round2_fixes.sql', '6b9f959b027fb9b4f8a617214ad7461e'),
  ('0176_turn_clock_aid.sql', '6921d1ae667c2d16e62cdc33460c8c63'),
  ('0177_round3_texts.sql', '1de7acb7877bb2bb525d167b9940c672'),
  ('0178_companion_trees.sql', '2ccf315d9415ee8df4d1ab5d9714cd70'),
  ('0179_gold_guard.sql', '52a20eb789ebf0cf496171ab2a3ee454'),
  ('0180_l10n_top_bar.sql', 'd3debf1190d20135dd532429b8d7b469'),
  ('0181_aid_and_kills.sql', '22ddc2ec53f0ce428336634d4d4c4b7c'),
  ('0182_l10n_kill_counts.sql', 'dfaf7952deb1357097bf421cc0cf5e50'),
  ('0183_ground_loot.sql', '5595acf0eb85f8806d971e6fa6a660cf'),
  ('0184_royal_court.sql', '862c66c9597cc4ade1668d83e1dd25ca'),
  ('0185_charters.sql', '3d11abaa0572d8972cc6f363ed64701f'),
  ('0186_guild_service.sql', '4fa83ef0df26aaed29ce444bff2ba155'),
  ('0187_siege_engines.sql', '84cacc6e945bfe1af87f9940cac1b50a'),
  ('0188_siege_field_fixes.sql', 'e41b9e0d4cfeb5a5ea526d77f52ca813'),
  ('0189_target_choice.sql', '13577b454d2d4c4f4eddf4b82853e7d6'),
  ('0190_group_farming.sql', '72376efe796e26cf21b0d11a15ad2081'),
  ('0191_app_install.sql', 'c42ce3ed8a7388a9c2b0f1353a59df73'),
  ('0192_wreck_path.sql', '203a5c4e89fae221ff5b0d94a51e1a78'),
  ('0193_l10n_people_tab.sql', '160c9a4cab1b652a1f7971a5b9d0fb88'),
  ('0194_l10n_people_crash.sql', 'fa31887009cf08ac9b605706a5a7f4f3'),
  ('0195_l10n_sweep_fixes.sql', '5da667a087675027c01a62ced0d08545'),
  ('0196_l10n_map_speed.sql', 'd8b04e5f8b2d7b3d905b1c98e9f69cb7'),
  ('0197_l10n_login_retry.sql', '515354738f3ff8eab93c81ce495fa74a'),
  ('0198_trade_posts.sql', 'c3afc28093a68cf5228c19b4ffcab0ac'),
  ('0199_world_events.sql', '12fe145f587b411919abb2b90a91bead'),
  ('0200_merchant_embassies.sql', 'e8dc28668e01ffd9e218be372ffa3722'),
  ('0201_roads_and_rivals.sql', 'ee7f9a05dbb17d5ac99f31728944fc80'),
  ('0202_farm_falloff.sql', '734b80f907b4bc015b0588222424b2df'),
  ('0203_night_and_weather.sql', '15883b8f0a9a67c897952a8657aaa1cd'),
  ('0204_gloom_at_the_walls.sql', '836e8fbed3af081ceb05e71665c8e843'),
  ('0205_walking_timed.sql', '0a0f95884876c9d3a86b87654c11dff7'),
  ('0206_trade_pick_amount.sql', '4d5866557eeff4bd98f2b93337b6796b'),
  ('0207_siege_aid_scale.sql', 'bc42224e73884ef7b935ff0bd35d4ea2'),
  ('0208_siege_rounds_companions.sql', '38d00116fb861e7d90a939e928e0ba44'),
  ('0209_field_care.sql', 'dc25dac1d740fc4e1a5b3c69eb13e2c0'),
  ('0210_siege_pace_night.sql', '487e9f8bd6d68bf5f1725bbaecc001d8'),
  ('0211_mana_recovery.sql', '6b3680fc4184e7e93cbd5ee57f4247e2'),
  ('0212_hero_portrait.sql', 'df49249720ab9a8964c9e96d7e59885e'),
  ('0213_place_spots.sql', 'ff8f8b4418ded2779e695aba53ba9c01'),
  ('0214_settlement_income.sql', '0bba53935ad57d56b1972c595bec682e'),
  ('0215_settlement_trade.sql', '74056dbfcca438aed7e41ddfcb5b3d99'),
  ('0216_ua_catch_up.sql', 'ef6ed26ddbcdb9687bdc6d5262e91f1c'),
  ('0217_english_names_note.sql', '76d659b4520d633a95fb8dcafd5e1ed0'),
  ('0218_water_trade_max.sql', '3924c6f028e97b918e5ad7afe96b8e17'),
  ('0219_l10n_phone_top_bar.sql', 'a85bf04678e08e19f5abb293730b8b65'),
  ('0220_l10n_email_auth.sql', 'e2a07cca5c03539127d471f2aea4537d'),
  ('0221_net_perf.sql', '7bbe04de244257f17458282b3bef0dbf'),
  ('0222_test_lab.sql', '3309ee28b60399e4abb81dfb97b6e0e7'),
  ('0223_craft_no_batch_limit.sql', '6b253a8a21cbbe5bfa8486d9c62e3391'),
  ('0224_lab_release.sql', '7d0522eff200d3c179e8d29151310b16'),
  ('0225_lab_life.sql', '75d4e929272b86af6269b17bb4bf363c'),
  ('0226_tool_group_names.sql', '99a9021d8cf90a42fcfb639d18ee2472'),
  ('0227_tool_work_stats.sql', 'af4d50ff4e73a8eacdb8ab696bd6a4e7'),
  ('0228_cooking_quality.sql', 'e5b80bd39f321df74ca4d8de9f43a282'),
  ('0229_hunger_thirst.sql', '29e2376fc97351d38def9d83511237e6'),
  ('0230_dish_market.sql', '8aaf5e1f81410535947a379020aa9245'),
  ('0231_camps.sql', 'b51d9b30ac08ef24d6f04feb93e3ce01'),
  ('0232_shared_fires.sql', 'b437aacf8a15d8f91c682244f2ee4ef9'),
  ('0233_tool_sources.sql', '0d03b28836cad8f72d905a914a832447'),
  ('0234_camp_gear.sql', '26a70baba5cfa3bd1801182a76996aaa'),
  ('0235_trade_goods.sql', 'e232e0ddbcd2e70aa43e994017f76cda'),
  ('0236_diplomacy.sql', '0fb6272e56b0cde63c7331cfec59d535'),
  ('0237_wars.sql', 'fdbc333324028661125ca5a62a427acd'),
  ('0238_siege_notice.sql', 'e707888aaf030c6bbcb4fde1748f15d9'),
  ('0239_war_score.sql', '9811de767f30c966542d56627ba6d1db'),
  ('0240_war_kingdoms.sql', '8fc963ed8a87a2c4369b344df5105ad0'),
  ('0241_war_badge.sql', 'fea9debe801b71f93448da3d581edbae'),
  ('0242_guild_hall.sql', 'b4b41644ef096b6598f6ba1e5bcb5453'),
  ('0243_kingdom_founding.sql', '3d8cf87e355bef9f85d6650446206730'),
  ('0244_living_kingdoms.sql', 'fd91c3bc91e3e2a1ef51a2a501745d8e'),
  ('0245_war_fixes.sql', '986831412280907989ab26c3397ee20c'),
  ('0246_war_counter.sql', 'fa7ee0b082b71d9aea3e283a24fa9464'),
  ('0247_camp_food.sql', 'fe2998b34c8905d867b839a43ce6c3e3'),
  ('0248_l10n_simple_screen.sql', 'ef6133d173f89a5d51b9e441a2ac381b'),
  ('0249_first_hour.sql', '4f57bfba5359f86998ae0a243d9ea314'),
  ('0250_home_hunting.sql', '3986e467877808be9ade74860805b9b5'),
  ('0251_fair_fights.sql', 'ad2e603fd90128a34e0e637e755d7d43'),
  ('0252_bounty_boards.sql', 'e7e5c59d90cfc5192060618f1fc9281b'),
  ('0253_kingdom_story.sql', '5d158fef6a6b51a051a51de7ba042d8f'),
  ('0254_l10n_midgame.sql', '54a9670621ca4e241fc3ff00ecbab2cf'),
  ('0255_skill_combos.sql', 'f521c533af12150464e42fd1b9da3fcb'),
  ('0256_answers.sql', 'adcf87ad3570f258fdb507ee41b25a10'),
  ('0257_wide_web.sql', '793f401ec6e07e67b868ecc905252dfc'),
  ('0258_living_magic.sql', 'b0dfc313cab8369f9a228d11f88217c3'),
  ('0259_sixteen_trees.sql', 'f6d8fc4a682399ec671008aba9369e00'),
  ('0260_mimic.sql', 'd2c640465f534d36ea8605883c857054'),
  ('0261_artificer.sql', '6f976ff66d8be8f9e18687a381217627'),
  ('0262_oathsworn.sql', '56dbadf48af50f8f0523f932eba634b9'),
  ('0263_twinsoul.sql', '9ef44fa7560460d77110bacfad56baee'),
  ('0264_marshal.sql', 'cce289575beba056da2b3ffa9852d398'),
  ('0265_hourkeeper.sql', 'de1240aaed91b5ff618d59438b944e64'),
  ('0266_augur.sql', '67e5208b9f9635077a090eba04c2e43a'),
  ('0267_deathless.sql', '50651f6efe447471d75df48b3e7508fb'),
  ('0268_tidecaller.sql', '13c769a390d8876bf097edf07b1e979b'),
  ('0269_unwritten.sql', '4e1d0f8b4e1da64726bbad57d6ad8c30'),
  ('0270_test_pass.sql', '4624d3307fe82833337298654c9ea9b3'),
  ('0271_night_work.sql', 'cb0e8ed50639ce7202f70bf2f11a9ace'),
  ('0272_fair_prices.sql', 'fe66a4d9c4071cd1367411c339388240'),
  ('0273_temper.sql', '89591d88e88dd42962e53e2acac86c09'),
  ('0274_honest_pay.sql', '37feb3f37155191b60326bf0e66c47b6'),
  ('0275_homes.sql', '1f1f09800ae2518eeb9a5a9ea7efecaf'),
  ('0276_islands.sql', '0ed3185893982c336ffc309eb8c65de9'),
  ('0277_eighteen_tiers.sql', 'cc2d4b4be0dc2c69105e3d540e85fd25'),
  ('0278_ships.sql', '609f5d388ab4d0a69066bab17c4f0850'),
  ('0279_rooms.sql', '6f2d25086a11de095c7293b84d17c470'),
  ('0280_town_orders.sql', '14ab1b9b0692735cc04d15b360089323'),
  ('0281_open_doors.sql', 'd5eabc504cfac92580b6947990e8a63c'),
  ('0282_cloth.sql', '7f225e464237b149a6cdbe53767bbd36'),
  ('0283_sea_battles.sql', '84874b11a64338aa610c5927544453c1'),
  ('0284_bank.sql', '9b3550f99035d92c7c80e01751239996'),
  ('0285_hearts.sql', 'bbc42dad88d3bf5c43c7a4293039aea2'),
  ('0286_reforge.sql', '979a23e6f4acbb6afa2da56ea1a09590'),
  ('0287_sea_robbery.sql', '83d855beae5683fb1730c587f739b620'),
  ('0288_whalefall.sql', '1c885f262202109ad15043d5984b70ba'),
  ('0289_shapes.sql', '759da5dbff62d9b9338ab07ae415bab3'),
  ('0290_armor_shapes.sql', '8abcf462c15c3c460361028affb266f7'),
  ('0291_jewels.sql', 'ae24494257cffafa439922a2503f1c4a'),
  ('0292_big_parties.sql', '4de030df8df18f2c593dde7031f04988'),
  ('0293_tools.sql', 'ab2dc211c64888553130e929547e2ea3'),
  ('0294_sunless_coast.sql', '027f0e32bf858dfedeb8ca12d1342d0e'),
  ('0295_brews.sql', 'ef97b3c024f2997a9ce3e5731109bac5'),
  ('0296_worldsend.sql', 'edbb86ed6e78f4539d6b29fae2585d6a'),
  ('0297_trial_fixes.sql', '145d43890fba19b1fead04ede772b9c3'),
  ('0298_mannequin.sql', '8971f2199288b1f3289cc3e75d82492b'),
  ('0299_open_lists.sql', '6da47c5650edf3b0ffb7e28a1357ec67'),
  ('0300_true_names.sql', '28ce94600b2af2ed686bb07a9e53cf90'),
  ('0301_l10n_phone_workbench.sql', '36e279a31593d18690b03019f55ba8b2'),
  ('0302_fight_scene_texts.sql', 'cea95e1a865cce18bbf0d62a00c46bca'),
  ('0303_throne_scene_texts.sql', 'e94b2e6e319b3eff2c74b0817f83100a'),
  ('0304_steady_hands.sql', '8cc39a3aa7933f7dcfb967e6f9a63449'),
  ('0305_lighter_days.sql', '3f277f14b62793b760d20a6114311115'),
  ('0306_error_reports.sql', '26411d81e2fca893d7fe9da5c1d0e8b1'),
  ('0307_house_rules.sql', '-')
on conflict (name) do nothing;
-- /LOG

-- ------------------------------------------------------------------ 2. who may call what (last, so that it holds for this file too)

-- Without an account: the start page, the languages, crash reports, the API's own hook, and what the rules of open tables ask.
create or replace function public.visitor_functions() returns text[]
language sql immutable set search_path = '' as $$
  select array['before_request', 'content_revs', 'hidden_from_me', 'login_email', 'report_error', 'tr_dict', 'tr_languages', 'wanderer_open']
$$;

do $$
declare
  f record; roles text;
  -- Helpers of the server, and leftovers that no released game calls any more.
  shut constant text[] := array['admin_find', 'auto_salvage_bag', 'camp_station_q', 'char_stats', 'court_rep', 'echo_borrow', 'finish_hunt', 'gear_info',
    'get_my_state_v0185', 'has_titan_grip', 'hide_magic', 'junk_buy', 'land_food_garrison', 'land_food_pay', 'land_food_price', 'land_food_state',
    'land_granary_cap', 'land_waters', 'mount_bonus', 'my_tool_work', 'oath_known', 'perk_tree_spent', 'pvp_get', 'reset_perks',
    'role_fx', 'rune_refine_cost', 'rune_sockets', 'rune_value', 'siege_window', 'stl_food_picks', 'tool_tier', 'web_start_of'];
  inner_only constant text[] := array['call_count', 'caller_place', 'contact_gate', 'visitor_functions'];
begin
  for f in
    select p.oid::regprocedure sig, p.proname, p.prorettype = 'trigger'::regtype trg,
           has_function_privilege('authenticated', p.oid, 'execute') player, has_function_privilege('service_role', p.oid, 'execute') service
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.prokind in ('f', 'p') and pg_has_role(p.proowner, 'usage')
       and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')   -- not an extension's
  loop
    execute format('revoke execute on routine %s from public, anon, authenticated', f.sig);
    if f.service and not f.trg then execute format('grant execute on routine %s to service_role', f.sig); end if;
    -- What players could call stays open to them, now by name. Triggers fire without a right to call them.
    roles := concat_ws(', ', case when f.player and not f.trg and f.proname <> all (shut || inner_only) then 'authenticated' end,
                             case when f.proname = any (public.visitor_functions()) then 'anon' end);
    if roles <> '' then execute format('grant execute on routine %s to %s', f.sig, roles); end if;
  end loop;
end $$;

-- From now on a new function is closed until its migration opens it (also a plain helper that play() or another open plain function calls).
-- Without "in schema": what a schema adds cannot take away what is open everywhere.
alter default privileges for role postgres revoke execute on functions from public;
alter default privileges for role postgres in schema public revoke execute on functions from anon, authenticated;
-- Players read tables, where a rule lets them, and nothing else: every change goes through a function.
revoke insert, update, delete, truncate, references, trigger on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
alter default privileges for role postgres in schema public revoke insert, update, delete, truncate, references, trigger on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
do $$ begin
  if current_setting('server_version_num')::int >= 170000 then
    execute 'revoke maintain on all tables in schema public from anon, authenticated';
    execute 'alter default privileges for role postgres in schema public revoke maintain on tables from anon, authenticated';
  end if;
end $$;

-- ---- Ukrainian (written by scripts/l10n0307/gen.mjs) ----
-- Interface, patch notes and journal lines (8)
with t(k, uk, src) as (values
  ('🚩 Report', '🚩 Поскаржитися', '🚩 Report'),
  ('✉ Letter', '✉ Лист', '✉ Letter'),
  ('House Rules', 'Домашні правила', 'House Rules'),
  ('In fights between heroes every move is told by the server itself, so the other side''s turn shows at once, also to those who watch.', 'У боях між героями про кожен хід повідомляє сам сервер, тож хід суперника видно одразу, зокрема й тим, хто спостерігає.', 'In fights between heroes every move is told by the server itself, so the other side''s turn shows at once, also to those who watch.'),
  ('A letter can be reported now, like a line in the chat: open it and press 🚩 Report. The rules of the chat hold for letters too: whoever is muted cannot write them. A parcel without words may always travel.', 'Тепер можна поскаржитися на лист, як і на рядок у чаті: відкрийте його й натисніть «🚩 Поскаржитися». Правила чату діють і для листів: кому заборонено писати в чаті, той не пише й листів. Посилку без слів можна надіслати завжди.', 'A letter can be reported now, like a line in the chat: open it and press 🚩 Report. The rules of the chat hold for letters too: whoever is muted cannot write them. A parcel without words may always travel.'),
  ('Friend requests, invites, trades and challenges from the same hero leave one line in your log every ten minutes, not one for every try.', 'Запити в друзі, запрошення, пропозиції обміну й виклики від того самого героя залишають у вашому журналі один рядок на десять хвилин, а не рядок за кожну спробу.', 'Friend requests, invites, trades and challenges from the same hero leave one line in your log every ten minutes, not one for every try.'),
  ('The list of who is online comes from the server now. A hero whose player closed the game leaves it after about four minutes.', 'Список тих, хто в грі, тепер веде сервер. Герой, чий гравець закрив гру, зникає з нього приблизно за чотири хвилини.', 'The list of who is online comes from the server now. A hero whose player closed the game leaves it after about four minutes.'),
  ('Logging in with the name of your hero: on a connection you have used before, only your own wrong tries count.', 'Вхід за іменем героя: якщо ви вже входили з цього з''єднання, рахуються лише ваші власні хибні спроби.', 'Logging in with the name of your hero: on a connection you have used before, only your own wrong tries count.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.39.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (2)
with t(k, uk, src) as (values
  ('e_contact_often', 'Поки що ви вже досить разів звернулися до героя {0}. Спробуйте за кілька хвилин', 'You have asked {0} often enough for now. Try again in a few minutes'),
  ('e_contact_many', 'За короткий час ви звернулися до багатьох героїв. Спробуйте за кілька хвилин', 'You have asked many heroes in a short time. Try again in a few minutes')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.39.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
