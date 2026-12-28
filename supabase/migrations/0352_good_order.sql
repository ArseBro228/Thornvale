-- v0.42.6: good order at the server's door, and every deed counts once.
--
-- The game runs on a small free server: about half a processor core and 5 GB of traffic a month for everybody together. What is guaranteed here:
--   1. Every request has a size, a time and a number. Questions are counted like deeds; a page of a table has three seconds; a request reads the table it
--      names. Visitors (no account) read the world through one function, world_page(), and no table. Whoever plays the game does not come near any limit.
--   2. A call that carries the key of an earlier one is answered with "that went through": after a lost answer the game can ask again (src/lib/net.ts).
--   3. A craft is learned by one's own work, each piece once: what is gathered teaches when it is gathered, an order of the guild teaches for pieces the
--      hero made or gathered. Goods that change hands bring what was agreed and no lessons.
--   4. A house that stands behind a loan stays as it is until the loan is paid. A guest leaves one line in the journal of the house's owner. Tidying up a
--      journal waits for nobody. A new password from the administration ends the logins made with the old one.
--
-- The game before this version works with it as it is. The build of the site asks world_page() for what it lays beside its files (scripts/lib/shelf.mjs).
-- It runs in one transaction and may be run again. What locks tables comes last, and takes them all at one moment.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. A size, a time and a number for every request
-- ------------------------------------------------------------------------------------------------

insert into public.net_tune (key, val, note) values
  ('asks_per_min', 600, 'Most questions that travel on their own (not in play()) one account may ask in a minute, for each connection of the Data API. A page of a table counts as 3 (ask_weight()). 0 = no limit'),
  ('visitor_per_min', 400, 'The same for whoever has no account, by address. 0 = no limit'),
  ('read_ms', 3000, 'Longest time one page of a table may take, in milliseconds'),
  ('plain_only', 1, 'Tables answer the plain questions of the game (asked_plain()). 0 = every question that the row rules allow')
on conflict (key) do nothing;

-- What a question costs the server, against a small one.
create or replace function public.ask_weight(p_fn text) returns int
language sql immutable as $$
  select case when p_fn is null then 3 when p_fn in ('world_page', 'get_my_state') then 3 when p_fn = 'tr_news' then 6 when p_fn = 'clime_map' then 20 when p_fn = 'tr_dict' then 60 else 1 end
$$;

-- Questions run in transactions that may not write, so their numbers are kept in the connection itself (the Data API has a few and keeps them open):
-- the minute, and what each account or address has asked in it.
create or replace function public.ask_count(p_weight int) returns void
language plpgsql security definer set search_path = '' as $$
declare who text; lim int; j jsonb; m text; k text; n int;
begin
  begin
    who := coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''), nullif(current_setting('request.jwt.claims', true), '')::json ->> 'sub');
    select val::int into lim from public.net_tune where key = case when who is null then 'visitor_per_min' else 'asks_per_min' end;
    if coalesce(lim, 0) <= 0 then return; end if;
    who := coalesce(who, public.caller_place());
    if who is null then return; end if;                    -- nobody to count
    m := floor(extract(epoch from now()) / 60)::bigint::text;
    k := left(md5(who), 12);
    j := case when length(current_setting('req.asks', true)) between 1 and 60000 then current_setting('req.asks', true)::jsonb end;
    if j is null or j ->> 'm' is distinct from m then j := jsonb_build_object('m', m); end if;
    n := coalesce((j ->> k)::int, 0) + p_weight;
    perform set_config('req.asks', (j || jsonb_build_object(k, n))::text, false);
  exception when others then return;                       -- the game must not stop because of its counters
  end;
  if n > lim then
    raise exception 'Too many requests. Wait a moment.' using detail = public.err_ev('e_play_rate', '[]'::jsonb);
  end if;
end $$;
revoke all on function public.ask_count(int), public.ask_weight(text) from public, anon, authenticated;

create or replace function public.call_count() returns void
language plpgsql security definer set search_path = '' set lock_timeout = '1s' as $$
declare u uuid; lim int; cnt int; k text; twice boolean;
begin
  begin
    if current_setting('transaction_read_only') = 'on' then return; end if;
    u := coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''), nullif(current_setting('request.jwt.claims', true), '')::json ->> 'sub')::uuid;
    if u is null then return; end if;
    k := substring(left(split_part(current_setting('request.headers', true), ' tv/', 2), 32) from '^[0-9a-f]{16,32}');
    select val::int into lim from public.net_tune where key = 'direct_per_min';
    if coalesce(lim, 0) <= 0 and k is null then return; end if;
    insert into public.call_counts as s (user_id, keys) values (u, case when k is null then '{}' else array[k] end)
    on conflict (user_id) do update set
      n = case when s.win > now() - interval '60 seconds' then s.n + 1 else 1 end,
      win = case when s.win > now() - interval '60 seconds' then s.win else now() end,
      keys = case when k is null then s.keys else (array_prepend(k, s.keys))[1:20] end
    returning s.n, k = any(s.keys[2:]) into cnt, twice;
  exception when others then return;
  end;
  if twice then
    raise exception 'That went through the first time, only the answer was lost.' using detail = public.err_ev('e_call_done', '[]'::jsonb);
  end if;
  if lim > 0 and cnt > lim then
    raise exception 'Too many requests. Wait a moment.' using detail = public.err_ev('e_play_rate', '[]'::jsonb);
  end if;
end $$;

-- PostgREST calls this before every request, so what comes most often is through first.
create or replace function public.before_request() returns void
language plpgsql security definer set search_path = '' as $$
declare path text := coalesce(current_setting('request.path', true), ''); f text; who text; ask boolean;
  size bigint := coalesce(substring(left(split_part(current_setting('request.headers', true), '"content-length":"', 2), 15) from '^[0-9]+')::bigint, 0);
begin
  if path like '%/rpc/play' and size <= 2000000 then return; end if;      -- play() counts what it is asked itself
  who := coalesce(current_setting('role', true), '');
  if who not in ('anon', 'authenticated') then return; end if;
  f := substring(path from '/rpc/([^/]+)$');
  if f like 'admin\_%' or f like 'lab\_%' then return; end if;            -- the tools of the admins and of the test lab ask who is calling
  -- Only tables and functions are asked for here, in requests of a player's size.
  if path = '/' or f = 'graphql' or size > (case who when 'anon' then 100000 else 2000000 end) then
    raise exception 'Bad request' using detail = public.err_ev('e_play_bad', '[]'::jsonb);
  end if;
  if f is null then
    perform set_config('statement_timeout', coalesce((select t.val::int::text from public.net_tune t where t.key = 'read_ms'), '3000'), true);
    ask := true;
  else
    ask := f <> 'sync' and (f like '%\_state' or exists (select 1 from public.play_rules r where r.fn = f and r.kind = 'read')
      or coalesce((select bool_and(p.provolatile <> 'v') from pg_catalog.pg_proc p where p.proname = f and p.pronamespace = 'public'::regnamespace), false));
  end if;
  if ask or who = 'anon' then
    perform public.ask_count(public.ask_weight(f));
    return;
  end if;
  perform public.account_queue();
  perform public.call_count();         /* v0399 */
exception
  when raise_exception then raise;      -- "still running", "too many", "that went through": the player's own answer
  when others then return;              -- the game must not stop because of its queue
end $$;

-- True for a plain question to one table; it stands in the row rules of every table that players read. The Data API could also join tables in one request, name
-- a column many times and search with patterns: the game does none of that (the shelves of the shops come with their items, the one exception), so it is
-- refused at the first row. Functions, and whatever does not come through the Data API, are not concerned. Should a later Data API write the game's own
-- questions in another way, net_tune has the switch (plain_only).
create or replace function public.asked_plain() returns boolean
language plpgsql stable parallel restricted security definer set search_path = '' as $$
declare path text := coalesce(current_setting('request.path', true), ''); t text := coalesce(current_query(), '');
begin
  if path = '' or path like '%/rpc/%' then return true; end if;
  if (length(t) > 3000 or t ~ ' ~|@@' or length(t) - length(replace(t, 'LATERAL', '')) > (case when path like '%/shop\_stock' then 14 else 0 end))
     and coalesce((select s.val from public.net_tune s where s.key = 'plain_only'), 1) <> 0 then
    raise exception 'Bad request' using detail = public.err_ev('e_play_bad', '[]'::jsonb);
  end if;
  return true;
end $$;
revoke all on function public.asked_plain() from public, anon;
grant execute on function public.asked_plain() to authenticated;

-- A page of the world (up to 1,000 rows of a table whose changes are counted: content_changes), with the row rules of its table. Visitors read the world
-- with it: the build of the site, which lays the world beside the game's files.
create or replace function public.world_page(p_table text, p_columns text[] default null, p_order text[] default null, p_eq text[] default null, p_from int default 0) returns json
language plpgsql stable security definer set search_path = 'public' as $$
declare t oid; cols text; ord text; rule text; bad boolean; out json;
begin
  select c.oid into t from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname = p_table
     and exists (select 1 from public.content_changes x where x.name = p_table);
  with has as (select a.attname::text n from pg_attribute a where a.attrelid = t and a.attnum > 0 and not a.attisdropped)
  select coalesce(cardinality(p_columns), 0) > 100 or coalesce(cardinality(p_order), 0) > 5 or coalesce(p_from, 0) < 0 or (p_eq is not null and cardinality(p_eq) <> 2)
      or exists (select 1 from unnest(p_columns || p_order || p_eq[1:1]) w(n) where w.n is null or w.n not in (select h.n from has h)) into bad;
  if t is null or bad then raise exception 'Bad request' using detail = public.err_ev('e_play_bad', '[]'::jsonb); end if;
  select string_agg(format('x.%I', c.n), ', ' order by c.i) into cols from unnest(p_columns) with ordinality c(n, i);
  select string_agg(format('x.%I', c.n), ', ' order by c.i) into ord from unnest(p_order) with ordinality c(n, i);
  select coalesce(string_agg('(' || pg_get_expr(p.polqual, p.polrelid) || ')', ' or '), 'false') into rule from pg_policy p where p.polrelid = t and p.polcmd in ('r', '*') and p.polpermissive;
  execute format('select coalesce(json_agg(the_row), ''[]'') from (select %s from (select * from public.%I where %s) x where %s and %s order by %s limit 1000 offset $2) the_row',
      coalesce(cols, 'x.*'), p_table, rule,
      case when p_table = 'item_templates' then $q$x.id not like '%~%'$q$ else 'true' end,      -- a reforged piece always comes with its own data
      case when p_eq is null then 'true' else format('x.%I::text = $1', p_eq[1]) end, coalesce(ord, '1'))
    into out using p_eq[2], coalesce(p_from, 0);
  return out;
end $$;

-- What whoever has no account may call. The game's own words and the world's lie beside the site's files; the rest is the login.
create or replace function public.visitor_functions() returns text[]
language sql immutable set search_path = '' as $$
  select array['before_request', 'content_revs', 'login_email', 'report_error', 'tr_languages', 'tr_news', 'world_page']
$$;
do $$
declare f record;
begin
  for f in select p.oid::regprocedure sig, p.proname = any(public.visitor_functions()) yes from pg_proc p where p.pronamespace = 'public'::regnamespace
     and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
     and (p.proname = any(public.visitor_functions()) or has_function_privilege('anon', p.oid, 'execute')) loop
    if f.yes then execute format('grant execute on function %s to anon, authenticated', f.sig); else execute format('revoke execute on function %s from public, anon', f.sig); end if;
  end loop;
  -- Helpers that take or give whole rows of a table are the server's own tools.
  for f in select p.oid::regprocedure sig from pg_proc p where p.pronamespace = 'public'::regnamespace and has_function_privilege('authenticated', p.oid, 'execute')
     and exists (select 1 from pg_class c where c.relkind in ('r', 'p') and c.relnamespace = 'public'::regnamespace and (c.reltype = p.prorettype or c.reltype = any(p.proargtypes))) loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
  end loop;
end $$;

-- A batch is as long as net_tune says; a longer one is refused further down, without a look at each of its calls.
select pg_temp.patch('public.play(jsonb)', $a$  for i in 0 .. n - 1 loop
    kind := coalesce(public.play_kind(calls -> i ->> 'f'), 'no');$a$, $b$  for i in 0 .. least(n, 200) - 1 loop
    kind := coalesce(public.play_kind(calls -> i ->> 'f'), 'no');$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. Every call once
-- ------------------------------------------------------------------------------------------------

-- The game puts a key into its calls once the server says that it knows what to do with it.
select pg_temp.patch('public.play_info()', $a$jsonb_build_object('v', 1,$a$, $b$jsonb_build_object('v', 1, 'once', true,$b$);

-- ------------------------------------------------------------------------------------------------
-- 3. One's own work teaches, each piece once
-- ------------------------------------------------------------------------------------------------

-- What a piece counts for in an order of the guild.
create or replace function public.order_worth(p_kind text, p_tier numeric) returns int
language sql immutable as $$
  select case p_kind when 'resource' then 1 else 5 end * greatest(1, round(p_tier))::int
$$;

create or replace function public.own_work(cid uuid, p_prof text, p_worth bigint) returns void
language plpgsql security definer set search_path = 'public' as $$
begin
  if coalesce(p_worth, 0) <= 0 then return; end if;
  update public.character_proficiencies set own_work = least(1000000000, own_work + p_worth)::int where character_id = cid and prof_id = p_prof;
end $$;

-- Counts so much of it as taught, as far as there is any, and says how much that was.
create or replace function public.own_work_taught(cid uuid, p_prof text, p_worth bigint) returns int
language plpgsql security definer set search_path = 'public' as $$
declare n int;
begin
  select least(own_work, p_worth)::int into n from public.character_proficiencies where character_id = cid and prof_id = p_prof for update;
  if coalesce(n, 0) <= 0 then return 0; end if;
  update public.character_proficiencies set own_work = own_work - n where character_id = cid and prof_id = p_prof;
  return n;
end $$;

-- Material that comes into the world by this hero's hand: gathered, grown, taken from a beast, made (p_prof names the craft then). It counts as own work,
-- and herbs teach a little Alchemy.
create or replace function public.res_fresh(cid uuid, p_res text, p_qty int, p_prof text default null) returns void
language plpgsql security definer set search_path = 'public' as $$
declare r public.resources;
begin
  if coalesce(p_qty, 0) <= 0 then return; end if;
  select * into r from public.resources where id = p_res;
  perform public.own_work(cid, coalesce(p_prof, public.charter_res_prof(r.kind), case r.kind when 'essence' then 'enchanting' end), p_qty::bigint * public.order_worth('resource', r.tier));
  if r.kind = 'herb' then perform public.prof_gain(cid, 'alchemy', greatest(1, public.tier_xp(r.tier) * p_qty / 2)); end if;
end $$;
-- The same, put into the Resource Bag as far as there is room (res_add() alone is for goods that change hands or come back).
create or replace function public.res_gain(cid uuid, p_res text, p_qty int, p_prof text default null) returns int
language plpgsql security definer set search_path = 'public' as $$
declare n int := public.res_add(cid, p_res, p_qty);
begin
  perform public.res_fresh(cid, p_res, n, p_prof);
  return n;
end $$;
revoke all on function public.order_worth(text, numeric), public.own_work(uuid, text, bigint), public.own_work_taught(uuid, text, bigint), public.res_fresh(uuid, text, int, text), public.res_gain(uuid, text, int, text) from public, anon, authenticated;

do $$
declare f regprocedure;
begin
  foreach f in array array['public.gather_finish_v0206(uuid)', 'public.gather_food(uuid,public.zones,integer,integer,jsonb)', 'public.golden_fish(uuid,public.zones,integer,jsonb)', 'public.deep_hoard(uuid,integer,integer)',
      'public.spoils_take(uuid,text,text,integer,text,integer)', 'public.monster_food(public.battles)', 'public.auto_ff_wins(uuid,bigint,text,integer,numeric)', 'public.disenchant(bigint)']::regprocedure[] loop
    perform pg_temp.patch(f, 'public.res_add(', 'public.res_gain(');
  end loop;
end $$;
select pg_temp.patch('public.home_harvest(boolean)', 'if got > 0 then perform public.res_add(c.id, b.resource_id, got); end if;', 'if got > 0 then perform public.res_gain(c.id, b.resource_id, got); end if;');
select pg_temp.patch('public.home_harvest(boolean)', 'on conflict (home_id, resource_id) do update set qty = home_goods.qty + excluded.qty;', $b$on conflict (home_id, resource_id) do update set qty = home_goods.qty + excluded.qty;
      perform public.res_fresh(c.id, b.resource_id, box);$b$);
select pg_temp.patch('public.craft_untaxed(text,integer)', '    perform public.res_add(c.id, r.out_id, units);', $b$    perform public.res_gain(c.id, r.out_id, units, r.prof);$b$);
select pg_temp.patch('public.craft_untaxed(text,integer)', '  perform public.prof_gain(c.id, r.prof, greatest(1, round(xp))::int);', $b$  perform public.prof_gain(c.id, r.prof, greatest(1, round(xp))::int);
  if r.out_kind <> 'resource' then perform public.own_work(c.id, r.prof, units::bigint * public.order_worth(r.out_kind, r.tier)); end if;$b$);
select pg_temp.patch('public.craft_now(text,integer)', $a$if r.out_kind = 'resource' then perform public.res_add(c.id, r.out_id, extra);
        else$a$, $b$if r.out_kind = 'resource' then perform public.res_gain(c.id, r.out_id, extra, r.prof);
        else
          perform public.own_work(c.id, r.prof, extra::bigint * public.order_worth(r.out_kind, r.tier));$b$);
select pg_temp.patch('public.alchemy_bonus(uuid,text,integer)', 'extra := public.res_add(cid, r.out_id, extra);', 'extra := public.res_gain(cid, r.out_id, extra, r.prof);');
select pg_temp.patch('public.alchemy_bonus(uuid,text,integer)', 'do update set qty = public.character_consumables.qty + excluded.qty;', $b$do update set qty = public.character_consumables.qty + excluded.qty;
    perform public.own_work(cid, r.prof, extra::bigint * public.order_worth(r.out_kind, r.tier));$b$);
select pg_temp.patch('public.cook_core(uuid,jsonb,text,integer,boolean)', $a$  perform public.prof_gain(c.id, 'cooking', xp);$a$, $b$  perform public.own_work(c.id, 'cooking', v_made::bigint * public.order_worth('dish', d.tier));
  perform public.prof_gain(c.id, 'cooking', xp);$b$);

-- An order teaches for the hero's own work that has not taught before; for pieces of others it pays the gold.
select pg_temp.patch('public.order_fill(bigint,integer)', $a$  xp := round(q * case when o.kind = 'resource' then greatest(1, o.tier) else 5 * greatest(1, o.tier) end * (1 + 0.04 * rank))::int;$a$, $b$  xp := round(public.own_work_taught(c.id, o.prof, q::bigint * public.order_worth(o.kind, o.tier)) * (1 + 0.04 * rank))::int;$b$);

-- ------------------------------------------------------------------------------------------------
-- 4. Houses, journals, passwords
-- ------------------------------------------------------------------------------------------------

select pg_temp.patch('public.home_room_remove(text)', $a$  if p_kind = 'cellar' then
    select * into z$a$, $b$  if exists (select 1 from public.bank_accounts where owner_id = c.id and loan is not null and loan_backed) then
    raise exception 'Your houses stand behind your loan at the bank. Pay it back first' using detail = public.err_ev('e_bank_house', '[]'::jsonb);
  end if;
  if p_kind = 'cellar' then
    select * into z$b$);

select pg_temp.patch('public.home_sign(bigint,text)', $a$'g')); fresh boolean;$a$, $b$'g')); fresh boolean; told text;$b$);
select pg_temp.patch('public.home_sign(bigint,text)', $a$  if fresh then perform public.write_log(h.owner_id, 'info', format('%s left a line in the guest book of your house in %s.', c.name, (select name from public.zones where id = h.city))); end if;$a$, $b$  -- one line for each guest, as long as it stands in the owner's journal
  told := format('%s left a line in the guest book of your house in %s.', c.name, (select name from public.zones where id = h.city));
  if fresh and not exists (select 1 from public.adventure_log where character_id = h.owner_id and body = told) then perform public.write_log(h.owner_id, 'info', told); end if;$b$);

-- Old lines go when a new one comes. A line that another request is taking out at this moment is left to that request.
do $$
declare src text := pg_get_functiondef('public.write_log(uuid,text,text)'::regprocedure); new text;
begin
  if position('skip locked' in src) > 0 then return; end if;
  new := regexp_replace(src, 'delete from public\.adventure_log where (character_id = cid.*? limit 1\));', 'delete from public.adventure_log where ctid = any (array(select ctid from public.adventure_log where \1 for update skip locked));');
  if new = src then raise exception 'write_log() looks different from what 0352 expects'; end if;
  execute new;
end $$;

select pg_temp.patch('public.admin_set_password(uuid,text)', $a$  delete from public.login_attempts where name_lower = lower(c.name);$a$, $b$  -- Logins made with the old password end: whoever knows the new one logs in again.
  if u.id <> auth.uid() then
    if to_regclass('auth.refresh_tokens') is not null then execute 'delete from auth.refresh_tokens where user_id::text = $1' using u.id::text; end if;
    if to_regclass('auth.sessions') is not null then execute 'delete from auth.sessions where user_id = $1' using u.id; end if;
  end if;
  delete from public.login_attempts where name_lower = lower(c.name);$b$);

-- ------------------------------------------------------------------------------------------------
-- 5. What locks tables
-- ------------------------------------------------------------------------------------------------

-- All of them at one moment, or none: whoever waits for a table while holding another can wait for each other for good. This step never waits, so nobody
-- stands behind it; it tries again until no request is under way. A hosted project borrows tables of the login, the storage and the live channels whenever a
-- row rule changes (supautils.policy_grants names them), so they belong to the same moment. (scripts/release-bundle.mjs does this before its first migration.)
do $$
declare t text; n int := 0;
begin
  select string_agg(format('only %I.%I', s.nspname, c.relname), ', ' order by c.oid) into t from pg_class c join pg_namespace s on s.oid = c.relnamespace
   where c.relkind in ('r', 'p') and case when s.nspname = 'public' then pg_has_role(c.relowner, 'usage')
     else s.nspname || '.' || c.relname in (select jsonb_array_elements_text(nullif(g.setting, '')::jsonb -> current_user::text) from pg_settings g where g.name = 'supautils.policy_grants')
      and has_schema_privilege(s.oid, 'usage') and has_table_privilege(c.oid, 'update, delete, truncate') end;
  loop
    begin
      execute 'lock table ' || t || ' in access exclusive mode nowait';
      exit;
    exception when lock_not_available then
      n := n + 1;
      if n > 300 then raise exception 'The game was busy all the time. Nothing was changed: try again in a quieter moment'; end if;
      perform pg_sleep(0.1);
    end;
  end loop;
end $$;

-- The keys of an account's last calls (see 2.).
alter table public.call_counts add column if not exists keys text[] not null default '{}';

-- What the hero made and gathered in this craft, in the worth an order counts it with, and no order has taught them for yet.
do $$
begin
  if not exists (select 1 from pg_attribute where attrelid = 'public.character_proficiencies'::regclass and attname = 'own_work' and not attisdropped) then
    alter table public.character_proficiencies add column own_work int not null default 0;
    comment on column public.character_proficiencies.own_work is 'Worth (order_worth) of what the hero made or gathered in this craft and no order has taught them for yet';
    -- To begin with: a twentieth of what they have learned, and what they hold today.
    update public.character_proficiencies p set own_work = least(1000000, p.xp / 20 + coalesce(s.worth, 0))
      from public.character_proficiencies o left join (
        select h.cid, h.prof, sum(h.worth) worth from (
          select g.cid, coalesce(public.charter_res_prof(r.kind), m.prof) prof, g.qty::bigint * greatest(1, r.tier) worth
            from (select character_id cid, resource_id, qty from public.character_resources union all select x.owner_id, y.resource_id, y.qty from public.home_goods y join public.homes x on x.id = y.home_id) g
            join public.resources r on r.id = g.resource_id
            left join lateral (select c.prof from public.recipes c where c.out_kind = 'resource' and c.out_id = r.id and c.prof is not null order by c.tier limit 1) m on true
          union all select k.character_id, 'alchemy', k.qty::bigint * 5 * greatest(1, m.tier) from public.character_consumables k
            join lateral (select c.tier from public.recipes c where c.out_kind = 'consumable' and c.out_id = k.consumable_id order by c.tier limit 1) m on true
          union all select d.character_id, 'cooking', d.qty::bigint * 5 * greatest(1, round(w.tier)) from public.character_dishes d join public.dishes w on w.id = d.dish_id
          union all select i.character_id, m.prof, 5 * greatest(1, m.tier) from public.inventory i
            join lateral (select c.prof, c.tier from public.recipes c where c.out_kind = 'item' and c.out_id = i.item_id and c.prof is not null order by c.tier limit 1) m on true where i.maker_id = i.character_id
        ) h group by 1, 2) s on s.cid = o.character_id and s.prof = o.prof_id
     where p.character_id = o.character_id and p.prof_id = o.prof_id;
  end if;
end $$;

-- (Herbs teach where they are gathered now: res_fresh().)
drop trigger if exists herb_alchemy_xp on public.character_resources;
drop function if exists public.herb_alchemy_xp();

-- Who reads which table.
do $$
declare t record;
begin
  for t in select c.oid::regclass name from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm', 'f') and has_table_privilege('anon', c.oid, 'select') loop
    execute format('revoke select on %s from anon', t.name);
  end loop;
  for t in select c.oid::regclass name, p.polname, pg_get_expr(p.polqual, p.polrelid) rule from pg_policy p join pg_class c on c.oid = p.polrelid
            where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and p.polcmd in ('r', '*') and p.polpermissive and has_table_privilege('authenticated', c.oid, 'select')
              and coalesce(position('asked_plain(' in pg_get_expr(p.polqual, p.polrelid)), 0) = 0 loop
    execute format('alter policy %I on %s using ((select public.asked_plain()) and (%s))', t.polname, t.name, t.rule);
  end loop;
end $$;
-- ---- Ukrainian (written by npm run l10n -- 0352) ----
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

-- Interface, patch notes and journal lines (12)
with t(k, uk, src) as (values
  ('Order gear, potions, dishes or materials from your guild''s specialists. The gold is put aside when you post; a specialist with Work Orders or Supply Contracts in that profession''s charter fills the order by parcel to the post where you posted it, and is paid for each piece. What the specialist made or gathered with their own hands also teaches them the craft, each piece once.', 'Замовляй спорядження, зілля, страви чи матеріали у фахівців своєї гільдії. Золото відкладається, коли ти розміщуєш замовлення; фахівець із Замовленнями чи Контрактами на постачання в грамоті цієї професії виконує його посилкою на ту пошту, де залишено замовлення, і отримує плату за кожну річ. Те, що фахівець зробив чи зібрав власними руками, ще й навчає його ремесла, кожна річ один раз.', 'Order gear, potions, dishes or materials from your guild''s specialists. The gold is put aside when you post; a specialist with Work Orders or Supply Contracts in that profession''s charter fills the order by parcel to the post where you posted it, and is paid for each piece. What the specialist made or gathered with their own hands also teaches them the craft, each piece once.'),
  ('<strong>Guild orders</strong>: on the Treasury page of the Guild tab, members post orders for gear, potions, dishes or materials with the gold put aside. A specialist with Work Orders or Supply Contracts in that profession''s charter fills them by parcel to the post where the order was posted, and is paid for each piece. Their own work also teaches them the craft, each piece once. For somebody else''s work there is only the gold.', '<strong>Замовлення гільдії</strong>: на сторінці «Скарбниця» вкладки «Гільдія» учасники розміщують замовлення на спорядження, зілля, страви чи матеріали, відкладаючи під них золото. Фахівець із Замовленнями чи Контрактами на постачання в грамоті цієї професії виконує їх посилкою на ту пошту, де розмістили замовлення, і отримує плату за кожну річ. Власна робота ще й навчає ремесла, кожна річ один раз. За чужу роботу є лише золото.', '<strong>Guild orders</strong>: on the Treasury page of the Guild tab, members post orders for gear, potions, dishes or materials with the gold put aside. A specialist with Work Orders or Supply Contracts in that profession''s charter fills them by parcel to the post where the order was posted, and is paid for each piece. Their own work also teaches them the craft, each piece once. For somebody else''s work there is only the gold.'),
  ('Something went wrong on the server, and nothing was changed. The administration has been told.', 'На сервері щось пішло не так, і нічого не змінилося. Адміністрація вже знає про це.', 'Something went wrong on the server, and nothing was changed. The administration has been told.'),
  ('Fair Scales', 'Чесні терези', 'Fair Scales'),
  ('Every land from level 6 on drops armor of all four kinds now: 90 new pieces of robes, light, medium and heavy armor join the ones you know.', 'Кожен край від 6 рівня тепер дає броню всіх чотирьох видів: 90 нових речей (мантії, легка, середня й важка броня) стали поруч зі знайомими.', 'Every land from level 6 on drops armor of all four kinds now: 90 new pieces of robes, light, medium and heavy armor join the ones you know.'),
  ('Trade posts count a load piece by piece, and a post is back at its usual price within hours, not a day. A delivery contract pays by the price of the day at the place you bring the goods to.', 'Торгові пости рахують вантаж штука за штукою, а звична ціна повертається за кілька годин, а не за добу. Контракт на доставку платить за ціною дня там, куди ти привозиш товар.', 'Trade posts count a load piece by piece, and a post is back at its usual price within hours, not a day. A delivery contract pays by the price of the day at the place you bring the goods to.'),
  ('The Junk Dealer pays for a piece as it was found or made: runes, enchantments, tempers and hearts add nothing to his price. The lots on his own cart cost what a hero of their level can afford.', 'Лахмітник платить за річ таку, якою її знайшли чи зробили: руни, зачарування, гартування й серця нічого не додають до його ціни. А речі на його власному візку коштують стільки, скільки може дозволити собі герой їхнього рівня.', 'The Junk Dealer pays for a piece as it was found or made: runes, enchantments, tempers and hearts add nothing to his price. The lots on his own cart cost what a hero of their level can afford.'),
  ('Siegewrights: your machines hit two and a half times as hard as those of other Artificers.', 'Облогові майстри: ваші машини б’ють у два з половиною рази сильніше за машини інших Механіків.', 'Siegewrights: your machines hit two and a half times as hard as those of other Artificers.'),
  ('If your connection drops in the middle of a gift, a letter or a bid, the game asks again by itself, and nothing is done twice. If it went through the first time, it tells you so.', 'Якщо зв’язок обірветься посеред подарунка, листа чи ставки, гра перепитає сама, і нічого не станеться двічі. А якщо все вдалося ще з першого разу, вона так і скаже.', 'If your connection drops in the middle of a gift, a letter or a bid, the game asks again by itself, and nothing is done twice. If it went through the first time, it tells you so.'),
  ('Your own work teaches you your craft, each piece once: what you gather, brew, cook and forge yourself. A guild order teaches you for your own work, too. Goods that came from somebody else bring the gold and no lesson.', 'Ремесла вчить власна праця, кожна річ один раз: те, що ти сам або сама збираєш, вариш, готуєш і куєш. Замовлення гільдії теж учить за власну працю. За чужий товар ти отримаєш золото, але не науку.', 'Your own work teaches you your craft, each piece once: what you gather, brew, cook and forge yourself. A guild order teaches you for your own work, too. Goods that came from somebody else bring the gold and no lesson.'),
  ('A house that stands behind your loan at the bank keeps its rooms until the loan is paid back. A guest leaves one line in your journal, however often they write in the guest book.', 'Дім, під який узято позику в банку, зберігає свої кімнати, доки позику не повернено. Гість лишає у твоєму журналі один рядок, хоч скільки разів писатиме в гостьовій книзі.', 'A house that stands behind your loan at the bank keeps its rooms until the loan is paid back. A guest leaves one line in your journal, however often they write in the guest book.'),
  ('When something goes wrong on the server, the game says so in plain words and lets us know by itself.', 'Коли на сервері щось іде не так, гра каже про це простими словами й сама дає нам знати.', 'When something goes wrong on the server, the game says so in plain words and lets us know by itself.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0352 migration'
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

-- Error codes (1)
with t(k, uk, src) as (values
  ('e_call_done', 'Усе вдалося ще з першого разу, загубилася лише відповідь.', 'That went through the first time, only the answer was lost.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, '0352 migration'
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
