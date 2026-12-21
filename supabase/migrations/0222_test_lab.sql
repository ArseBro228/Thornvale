-- v0.31.2: the Test lab. Admins on a TEST server make test heroes ("bots"), set them up in bulk, move them, give
-- them commands (anything a player can do), let them act on their own and skip time, so that any scenario with
-- many players can be tried by hand.
--
-- WHERE IT WORKS. Nowhere, until someone turns it on in SQL on that database:
--     update public.lab_switch set enabled = true;
-- and never on the players' database, whatever the switch says (lab_on() looks for the players' project in the
-- request). Every lab function starts with lab_check(): admins only, test server only.
--
-- HOW A BOT ACTS. A bot is an ordinary hero with an ordinary account that nobody can log in to. lab_as() puts the
-- bot's account id where auth.uid() reads it, calls the very function a player's browser would call, and puts the
-- admin's id back. So a bot obeys every rule of the game, and nothing here can do more than a player could.
-- Only bots can be worn: never a real player's hero.

-- ---- tables ------------------------------------------------------------------------------------------------

create table if not exists public.lab_switch (
  one        boolean primary key default true check (one),
  enabled    boolean not null default false,
  max_bots   int not null default 300,
  changed_at timestamptz not null default now()
);
insert into public.lab_switch default values on conflict do nothing;
alter table public.lab_switch enable row level security;
revoke all on public.lab_switch from public, anon, authenticated;

create table if not exists public.lab_bots (
  character_id uuid primary key references public.characters (id) on delete cascade,
  user_id      uuid not null,
  n            int not null,
  squad        text not null default '',
  made_by      text,
  made_at      timestamptz not null default now(),
  last         jsonb
);
alter table public.lab_bots enable row level security;
revoke all on public.lab_bots from public, anon, authenticated;

create table if not exists public.lab_scenarios (
  id         bigint generated always as identity primary key,
  name       text not null unique,
  about      text not null default '',
  steps      jsonb not null,
  made_by    text,
  updated_at timestamptz not null default now()
);
alter table public.lab_scenarios enable row level security;
revoke all on public.lab_scenarios from public, anon, authenticated;

-- ---- the locks ---------------------------------------------------------------------------------------------

-- True only where the lab may run: the switch is on, and the request did not come through the players' project
-- (its id is in the address of whoever signed the caller's token, and in the request's headers).
create or replace function public.lab_on() returns boolean
language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce((select enabled from public.lab_switch), false) then return false; end if;
  if coalesce(current_setting('request.jwt.claims', true), '') like '%xziudquvqhtipdupznku%'
     or coalesce(current_setting('request.headers', true), '') like '%xziudquvqhtipdupznku%' then
    return false;
  end if;
  return true;
end $$;
revoke all on function public.lab_on() from public, anon, authenticated;

-- Raises unless the caller is an admin on a test server; returns the admin's hero name.
create or replace function public.lab_check() returns text
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check();
begin
  if not public.lab_on() then
    raise exception 'The test lab only works on a test server' using detail = public.err_ev('e_lab_off', '[]'::jsonb);
  end if;
  return who;
end $$;
revoke all on function public.lab_check() from public, anon, authenticated;

-- Mass set-up should not write one line per hero into the admin history: the lab writes one line per order.
create or replace function public.admin_note(who text, c public.characters, act text, det text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(current_setting('lab.quiet', true), '') = '1' then return; end if;
  insert into public.admin_actions (admin_name, target_id, target_name, action, detail)
  values (who, c.id, c.name, act, left(det, 300));
  delete from public.admin_actions where id < (select max(id) - 2000 from public.admin_actions);
end $$;
revoke all on function public.admin_note(text, public.characters, text, text) from public, anon, authenticated;

create or replace function public.lab_note(who text, act text, det text) returns void
language sql security definer set search_path = public as $$
  insert into public.admin_actions (admin_name, target_id, target_name, action, detail)
  values (who, null, 'Test lab', act, left(det, 300));
$$;
revoke all on function public.lab_note(text, text, text) from public, anon, authenticated;

-- ---- acting as a bot ---------------------------------------------------------------------------------------

-- Puts an account id where auth.uid() reads it, for the rest of the transaction or until lab_unwear().
create or replace function public.lab_wear(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare cl text := nullif(current_setting('request.jwt.claims', true), '');
begin
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.jwt.claims', jsonb_set(coalesce(cl, '{}')::jsonb, '{sub}', to_jsonb(p_user::text))::text, true);
end $$;
revoke all on function public.lab_wear(uuid) from public, anon, authenticated;

create or replace function public.lab_unwear(p_sub text, p_claims text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_sub, ''), true);
  perform set_config('request.jwt.claims', coalesce(p_claims, ''), true);
end $$;
revoke all on function public.lab_unwear(text, text) from public, anon, authenticated;

-- Calls public.<p_fn>(name => value, ...) with the arguments in p_args and returns its answer as JSON.
-- Only functions a signed-in player may call, never admin, lab or batch functions. Values travel as parameters.
create or replace function public.lab_call(p_fn text, p_args jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare f record; names text[]; types oid[]; parts text[] := '{}'; i int; nm text; ty text; r jsonb; stmt text;
  args jsonb := coalesce(p_args, '{}'::jsonb);
begin
  if jsonb_typeof(args) <> 'object' then args := '{}'::jsonb; end if;
  for f in
    select p.oid, p.pronargs, p.pronargdefaults, p.prorettype, p.proretset,
           (select array_agg(a.nm order by a.ord) from unnest(coalesce(p.proargnames, '{}')) with ordinality a(nm, ord)
             where coalesce(p.proargmodes[a.ord], 'i') in ('i', 'b', 'v')) as in_names,
           (select array_agg(t.ty order by t.ord) from unnest(p.proargtypes::oid[]) with ordinality t(ty, ord)) as in_types
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.proname = p_fn and p.prokind = 'f'
       and p.prorettype <> 'trigger'::regtype
       and p.proname !~ '^(admin_|lab_|play$|play_|tr_)'
       and has_function_privilege('authenticated', p.oid, 'execute')
     order by p.pronargs
  loop
    names := coalesce(f.in_names, '{}'); types := coalesce(f.in_types, '{}');
    continue when coalesce(array_length(names, 1), 0) <> f.pronargs;                       -- unnamed arguments
    continue when exists (select 1 from jsonb_object_keys(args) k where k <> all (names));  -- an argument it has not
    continue when exists (select 1 from generate_series(1, f.pronargs - f.pronargdefaults) g where not args ? names[g]);
    parts := '{}';
    for i in 1 .. f.pronargs loop
      nm := names[i];
      continue when not args ? nm;
      ty := format_type(types[i], null);
      if (select typcategory from pg_type where oid = types[i]) = 'A' then
        parts := parts || format('%I => case when jsonb_typeof($1 -> %L) = ''array'' then array(select jsonb_array_elements_text($1 -> %L))::%s end', nm, nm, nm, ty);
      elsif ty in ('json', 'jsonb') then
        parts := parts || format('%I => ($1 -> %L)::%s', nm, nm, ty);
      else
        parts := parts || format('%I => ($1 ->> %L)::%s', nm, nm, ty);
      end if;
    end loop;
    if f.proretset then
      stmt := format('select coalesce(jsonb_agg(to_jsonb(x)), ''[]''::jsonb) from public.%I(%s) x', p_fn, array_to_string(parts, ', '));
      execute stmt into r using args;
    elsif f.prorettype = 'void'::regtype then
      stmt := format('select public.%I(%s)', p_fn, array_to_string(parts, ', '));
      execute stmt using args;
      r := null;
    else
      stmt := format('select to_jsonb(public.%I(%s))', p_fn, array_to_string(parts, ', '));
      execute stmt into r using args;
    end if;
    return r;
  end loop;
  raise exception 'No player action "%" takes these arguments', p_fn using detail = public.err_ev('e_lab_no_action', jsonb_build_array(p_fn));
end $$;
revoke all on function public.lab_call(text, jsonb) from public, anon, authenticated;

-- Runs one player action as the account p_user and returns null, or the game's refusal as text. Never raises.
create or replace function public.lab_try(p_user uuid, p_fn text, p_args jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare sub text := current_setting('request.jwt.claim.sub', true); cl text := current_setting('request.jwt.claims', true); msg text;
begin
  begin
    perform public.lab_wear(p_user);
    perform public.play_tidy();
    perform public.lab_call(p_fn, p_args);
  exception when others then
    get stacked diagnostics msg = message_text;
  end;
  perform public.lab_unwear(sub, cl);
  perform public.play_tidy();
  return msg;
end $$;
revoke all on function public.lab_try(uuid, text, jsonb) from public, anon, authenticated;

-- The values a command may name with $words: who gives the order, the bot itself, its neighbours in the list,
-- and things that wait for the bot (an invite, a duel, a trade). Looked up only when the command names them.
create or replace function public.lab_ctx(c public.characters, p_i int, p_all uuid[], me public.characters, p_text text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n int := coalesce(array_length(p_all, 1), 0); x jsonb; fid uuid; pid uuid; nid uuid;
begin
  fid := p_all[1];
  pid := p_all[case when p_i <= 1 then n else p_i - 1 end];
  nid := p_all[case when p_i >= n then 1 else p_i + 1 end];
  x := jsonb_build_object(
    'me', me.id, 'me_name', me.name, 'me_zone', me.location, 'me_spot', me.city_spot,
    'self', c.id, 'self_name', c.name, 'self_zone', c.location, 'self_spot', c.city_spot,
    'me_region', (select z.region from public.zones z where z.id = me.location),
    'self_region', (select z.region from public.zones z where z.id = c.location),
    'i', p_i, 'n', n,
    'first', fid, 'first_name', (select name from public.characters where id = fid),
    'prev', pid, 'prev_name', (select name from public.characters where id = pid),
    'next', nid, 'next_name', (select name from public.characters where id = nid));
  if p_text like '%$monster%' then
    x := x || jsonb_build_object('monster', (select m.id from public.monsters m where m.zone_id = c.location order by (m.kind = 'normal') desc, public.rnd() limit 1));
  end if;
  if p_text like '%$party%' then
    x := x || jsonb_build_object('party', (select party_id from public.party_invites where character_id = c.id order by created_at desc limit 1));
  end if;
  if p_text like '%$duel%' then
    x := x || jsonb_build_object('duel', (select id from public.pvp_fights
       where status in ('pending', 'active') and (c.id = any (side_a || side_b) or target = c.id or challenger = c.id) order by id desc limit 1));
  end if;
  if p_text like '%$trade%' then
    x := x || jsonb_build_object('trade', (select id from public.trades where status = 'open' and (a = c.id or b = c.id) order by id desc limit 1));
  end if;
  if p_text like '%$guild%' or p_text like '%_guild%' then
    x := x || jsonb_build_object(
      'guild', (select guild_id from public.guild_members where character_id = c.id),
      'first_guild', (select guild_id from public.guild_members where character_id = fid),
      'me_guild', (select guild_id from public.guild_members where character_id = me.id),
      'guild_invite', (select guild_id from public.guild_invites where character_id = c.id order by created_at desc limit 1));
  end if;
  if p_text like '%$friend_req%' then
    x := x || jsonb_build_object('friend_req', (select from_id from public.friend_requests where to_id = c.id order by created_at desc limit 1));
  end if;
  if p_text like '%$item%' then
    x := x || jsonb_build_object('item', (select id from public.inventory where character_id = c.id and not equipped order by id desc limit 1));
  end if;
  if p_text like '%$fight%' then
    x := x || jsonb_build_object('fight', (select id from public.party_fights where status = 'active' and open_help and zone_id = c.location order by id desc limit 1));
  end if;
  return x;
end $$;
revoke all on function public.lab_ctx(public.characters, int, uuid[], public.characters, text) from public, anon, authenticated;

-- Replaces $words in the arguments. "$me" as a whole value keeps its type (an id stays an id, a number a number);
-- inside a longer text ("Hello from $self_name") it is written out.
create or replace function public.lab_fill(p_args jsonb, p_ctx jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare t text := coalesce(p_args, '{}'::jsonb)::text; k text; v jsonb; inner_text text;
begin
  if position('$' in t) = 0 then return coalesce(p_args, '{}'::jsonb); end if;
  for k, v in select key, value from jsonb_each(p_ctx) order by length(key) desc, key loop
    t := replace(t, '"$' || k || '"', v::text);
    inner_text := case jsonb_typeof(v) when 'string' then substr(v::text, 2, length(v::text) - 2) when 'null' then '' else v::text end;
    t := replace(t, '$' || k, inner_text);
  end loop;
  return t::jsonb;
end $$;
revoke all on function public.lab_fill(jsonb, jsonb) from public, anon, authenticated;

-- The bots among p_ids, in the order given.
create or replace function public.lab_pick(p_ids uuid[]) returns table (ord int, bot public.lab_bots, hero public.characters)
language sql stable security definer set search_path = public as $$
  select u.ord::int, b, c
    from unnest(coalesce(p_ids, '{}')) with ordinality u(id, ord)
    join public.lab_bots b on b.character_id = u.id
    join public.characters c on c.id = b.character_id
   order by u.ord
$$;
revoke all on function public.lab_pick(uuid[]) from public, anon, authenticated;

-- THE COMMAND: every bot in p_bots does p_fn(p_args), each as itself, each on its own (one bot's refusal does not
-- stop the others). p_opts: all = the whole selection when the bots are sent in pieces (so $i, $next... still fit),
-- offset = how many came before this piece, full = send whole answers instead of their first 300 characters.
create or replace function public.lab_as(p_bots uuid[], p_fn text, p_args jsonb default '{}'::jsonb, p_opts jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare who text := public.lab_check();
  me public.characters; r record; res jsonb := '[]'::jsonb; ans jsonb; msg text; det text; args jsonb;
  sub text := current_setting('request.jwt.claim.sub', true); cl text := current_setting('request.jwt.claims', true);
  everyone uuid[] := coalesce((select array_agg(x::uuid) from jsonb_array_elements_text(case when jsonb_typeof(p_opts -> 'all') = 'array' then p_opts -> 'all' else '[]'::jsonb end) x), p_bots);
  v_off int := coalesce((p_opts ->> 'offset')::int, 0);
  full_answers boolean := coalesce((p_opts ->> 'full')::boolean, false);
  txt text := coalesce(p_args, '{}'::jsonb)::text; okn int := 0; bad int := 0;
begin
  if coalesce(array_length(p_bots, 1), 0) > 100 then
    raise exception 'At most 100 heroes per order' using detail = public.err_ev('e_lab_too_many', '[]'::jsonb);
  end if;
  select * into me from public.characters where user_id = auth.uid();
  for r in select * from public.lab_pick(p_bots) loop
    ans := null; msg := null; det := null;
    begin
      args := public.lab_fill(p_args, public.lab_ctx(r.hero, coalesce(array_position(everyone, (r.hero).id), v_off + r.ord), everyone, me, txt));
      perform public.lab_wear((r.bot).user_id);
      perform public.play_tidy();
      ans := public.lab_call(p_fn, args);
    exception when others then
      get stacked diagnostics msg = message_text, det = pg_exception_detail;
    end;
    perform public.lab_unwear(sub, cl);
    perform public.play_tidy();
    if msg is null then okn := okn + 1; else bad := bad + 1; end if;
    res := res || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'id', (r.hero).id, 'name', (r.hero).name, 'ok', msg is null, 'err', msg,
      'code', case when det like '{%' then det::jsonb ->> 'k' end,
      'r', case when msg is not null or ans is null then null when full_answers then ans else to_jsonb(left(ans::text, 300)) end)));
    update public.lab_bots set last = jsonb_strip_nulls(jsonb_build_object('at', now(), 'fn', p_fn, 'ok', msg is null, 'err', left(msg, 200)))
     where character_id = (r.hero).id;
  end loop;
  update public.characters set seen_at = now() where id in (select (x.hero).id from public.lab_pick(p_bots) x);
  if not coalesce((p_opts ->> 'quiet')::boolean, false) then
    perform public.lab_note(who, 'lab_order', format('%s as %s heroes: %s done, %s refused', p_fn, okn + bad, okn, bad));
  end if;
  return res;
end $$;
revoke all on function public.lab_as(uuid[], text, jsonb, jsonb) from public, anon;
grant execute on function public.lab_as(uuid[], text, jsonb, jsonb) to authenticated;

-- ---- setting heroes up -------------------------------------------------------------------------------------

-- Takes a hero out of whatever it shares with others, so it can be moved or removed: its fight with monsters,
-- its duels (the others in them are set free), its open trades.
create or replace function public.lab_unhook(p_char uuid) returns void
language plpgsql security definer set search_path = public as $$
declare foes uuid[];
begin
  delete from public.battles where character_id = p_char and status = 'active';
  select array_agg(distinct u) into foes
    from public.pvp_fights p cross join lateral unnest(p.side_a || p.side_b) u
   where p.status = 'active' and p_char = any (p.side_a || p.side_b) and u <> p_char;
  update public.pvp_fights set status = 'cancelled', ended_at = now()
   where status in ('pending', 'active') and (p_char = any (side_a || side_b) or challenger = p_char or target = p_char);
  update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null
   where action = 'pvp' and (id = p_char or id = any (coalesce(foes, '{}')));
  update public.trades set status = 'cancelled', closed_at = now() where status = 'open' and (a = p_char or b = p_char);
end $$;
revoke all on function public.lab_unhook(uuid) from public, anon, authenticated;

-- Sets one hero up as p_set says and returns what could not be done (a list of short texts).
-- Keys, in the order they are applied: squad, free, level, class, role, spec, race, side, profs, stats, gear, skills,
-- gold, items, consumables, resources, place, heal, hp_pct. Values 'auto' pick something sensible; 'spread' deals
-- classes, races and sides out in turn (by the hero's number p_i).
create or replace function public.lab_setup_one(p_char uuid, p_user uuid, p_set jsonb, p_i int, me public.characters) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters; notes jsonb := '[]'::jsonb; v text; e text; lv int; guard int := 0; ids text[]; z public.zones;
  v_spot text; st record; pts int; main text; gold0 bigint; it record; inv bigint; v_slot text; j jsonb; mx int; learnt int;
begin
  select * into c from public.characters where id = p_char;
  if c.id is null then return '["no such hero"]'::jsonb; end if;

  if p_set ? 'squad' then
    update public.lab_bots set squad = left(coalesce(p_set ->> 'squad', ''), 24) where character_id = c.id;
  end if;

  -- free: out of whatever holds the hero (a fight, a road, a party, Auto-Battle), so the rest can be done
  if coalesce((p_set ->> 'free')::boolean, false) then
    if p_user is not null then
      perform public.lab_try(p_user, 'stop_auto', '{}'::jsonb);
      perform public.lab_try(p_user, 'party_leave', '{}'::jsonb);
    end if;
    perform public.lab_unhook(c.id);
    update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null, walk_to = null,
           route = '{}', walk_route = '{}', road_from = null, road_ambush_at = null, road_ambush_monster = null, travel_left = null,
           gather_left = null, gather_auto = false, gather_run = null, auto_monster = null, group_auto = null
     where id = c.id;
  end if;

  if p_set ? 'level' then
    lv := least(greatest(coalesce((p_set ->> 'level')::int, 1), 1), public.max_level());
    if lv < c.level then notes := notes || to_jsonb(format('is already level %s (levels only go up)', c.level)); end if;
    loop
      select * into c from public.characters where id = p_char;
      exit when c.level >= lv or guard > 400;
      guard := guard + 1;
      perform public.give_xp(c.id, greatest(1, public.xp_to_next(c.level) - c.xp));
    end loop;
  end if;

  if nullif(p_set ->> 'class', '') is not null then
    v := p_set ->> 'class';
    ids := array(select distinct class from public.class_roles order by class);
    if v = 'spread' then v := ids[1 + (greatest(p_i, 1) - 1) % array_length(ids, 1)];
    elsif v = 'random' then v := ids[1 + floor(public.rnd() * array_length(ids, 1))::int]; end if;
    if not (v = any (ids)) then notes := notes || to_jsonb(format('unknown class %s', v));
    elsif c.class is distinct from v then
      perform public.initiate_class(c.id, v);
      update public.characters set role = null, subclass = null, subclass2 = null where id = c.id;
    end if;
    select * into c from public.characters where id = p_char;
  end if;

  if nullif(p_set ->> 'role', '') is not null and c.class is not null and p_user is not null then
    v := p_set ->> 'role';
    ids := array(select id from public.class_roles where class = c.class order by id);
    if v = 'auto' or v = 'spread' then v := ids[1 + (greatest(p_i, 1) - 1) % array_length(ids, 1)];
    elsif v = 'random' then v := ids[1 + floor(public.rnd() * array_length(ids, 1))::int]; end if;
    if c.role is distinct from v then
      if c.role is not null then update public.characters set role = null, subclass = null, subclass2 = null where id = c.id; end if;
      e := public.lab_try(p_user, 'choose_role', jsonb_build_object('p_role', v));
      -- "auto" means "if they can": a hero too young for a subclass simply has none yet
      if e is not null and not ((p_set ->> 'role') in ('auto', 'spread', 'random') and e ilike '%level%') then notes := notes || to_jsonb('subclass: ' || e); end if;
    end if;
    select * into c from public.characters where id = p_char;
  end if;

  if nullif(p_set ->> 'spec', '') is not null and c.class is not null and p_user is not null then
    v := p_set ->> 'spec';
    if v in ('auto', 'spread', 'random') then
      ids := array(select id from public.subclasses where class = c.class and (role is null or role = c.role) order by sort, id);
      v := case when coalesce(array_length(ids, 1), 0) = 0 then null
                when v = 'random' then ids[1 + floor(public.rnd() * array_length(ids, 1))::int]
                else ids[1 + (greatest(p_i, 1) - 1) % array_length(ids, 1)] end;
    end if;
    if v is not null and c.subclass is distinct from v then
      if c.subclass is not null then update public.characters set subclass = null, subclass2 = null where id = c.id; end if;
      e := public.lab_try(p_user, 'choose_subclass', jsonb_build_object('p_subclass', v));
      if e is not null and not ((p_set ->> 'spec') in ('auto', 'spread', 'random') and e ilike '%level%') then notes := notes || to_jsonb('specialization: ' || e); end if;
    end if;
    select * into c from public.characters where id = p_char;
  end if;

  if nullif(p_set ->> 'race', '') is not null then
    v := p_set ->> 'race';
    ids := array(select id from public.races order by id);
    if v = 'spread' then v := ids[1 + (greatest(p_i, 1) - 1) % array_length(ids, 1)];
    elsif v = 'random' then v := ids[1 + floor(public.rnd() * array_length(ids, 1))::int]; end if;
    begin perform public.admin_set_race(c.id, v);
    exception when others then get stacked diagnostics e = message_text; notes := notes || to_jsonb('race: ' || e); end;
  end if;

  if nullif(p_set ->> 'side', '') is not null then
    v := p_set ->> 'side';
    ids := array(select id from public.sides order by id);
    if v = 'spread' then v := ids[1 + (greatest(p_i, 1) - 1) % array_length(ids, 1)];
    elsif v = 'random' then v := ids[1 + floor(public.rnd() * array_length(ids, 1))::int];
    elsif v = 'mine' then
      -- an admin who has not chosen a side yet (a fresh hero) still gets heroes that can found guilds together
      v := coalesce(me.side, ids[1]);
    end if;
    if v is not null then
      begin perform public.admin_set_side(c.id, v);
      exception when others then get stacked diagnostics e = message_text; notes := notes || to_jsonb('side: ' || e); end;
    end if;
  end if;

  select * into c from public.characters where id = p_char;
  gold0 := c.gold;

  -- profs: every proficiency (weapons, armor, crafts, gathering) at least at this level
  if p_set ? 'profs' then
    lv := least(greatest(coalesce((p_set ->> 'profs')::int, 0), 0), 100);
    insert into public.character_proficiencies (character_id, prof_id, xp)
    select c.id, pr.id, public.prof_xp_for(lv) from public.proficiencies pr
    on conflict (character_id, prof_id) do update set xp = greatest(public.character_proficiencies.xp, excluded.xp);
  end if;

  -- stats: 'auto' spends every free point, most on what the class fights with, the rest on Vitality
  if p_set ->> 'stats' = 'auto' and c.stat_points > 0 and p_user is not null then
    pts := c.stat_points;
    select scale into main from public.char_stats(c.id);
    if main = 'int' then main := 'intellect'; end if;
    if main is null or main not in ('str', 'agi', 'intellect', 'dex', 'spirit', 'resolve') then main := 'str'; end if;
    e := public.lab_try(p_user, 'allocate_stat', jsonb_build_object('p_stat', main, 'p_amount', greatest(1, (pts * 0.6)::int)));
    if e is null and pts - greatest(1, (pts * 0.6)::int) > 0 then
      e := public.lab_try(p_user, 'allocate_stat', jsonb_build_object('p_stat', 'vit', 'p_amount', pts - greatest(1, (pts * 0.6)::int)));
    end if;
    if e is not null then notes := notes || to_jsonb('stats: ' || e); end if;
  end if;

  -- gear: 'auto' puts on the best thing of the hero's level in every main slot (the class's own kind of weapon)
  if p_set ->> 'gear' = 'auto' and p_user is not null then
    select * into c from public.characters where id = p_char;
    select * into st from public.char_stats(c.id);
    foreach v_slot in array array['weapon', 'chest', 'head', 'hands', 'feet', 'legs', 'shoulders', 'ring', 'necklace'] loop
      e := 'nothing fits';
      for it in
        select t.id, t.prof, t.prof_level from public.item_templates t
         where t.slot = v_slot and t.min_level <= c.level
           and coalesce(t.req_str, 0) <= greatest(st.str, 0) and coalesce(t.req_agi, 0) <= greatest(st.agi, 0)
           and coalesce(t.req_int, 0) <= greatest(st.intellect, 0) and coalesce(t.req_dex, 0) <= greatest(st.dex, 0)
           and (v_slot <> 'weapon' or t.wtype is not distinct from (select w.wtype from public.item_templates w where w.id = public.class_weapon(c.class)))
         order by t.min_level desc, t.value desc, t.id limit 3
      loop
        -- a test hero simply knows how to wear what it is given
        if it.prof is not null and coalesce(it.prof_level, 0) > 0 then
          insert into public.character_proficiencies (character_id, prof_id, xp) values (c.id, it.prof, public.prof_xp_for(it.prof_level))
          on conflict (character_id, prof_id) do update set xp = greatest(public.character_proficiencies.xp, excluded.xp);
        end if;
        begin
          inv := public.roll_item(c.id, it.id);
        exception when others then inv := null; end;
        continue when inv is null;
        e := public.lab_try(p_user, 'equip_item', jsonb_build_object('p_inventory_id', inv));
        exit when e is null;
        delete from public.inventory where id = inv and not equipped;
      end loop;
      if e is not null then notes := notes || to_jsonb(format('gear, %s: %s', v_slot, e)); end if;
    end loop;
  end if;

  -- skills: 'auto' learns what the hero's class and path offer at its level and equips as many as there are slots
  if p_set ->> 'skills' = 'auto' and p_user is not null then
    update public.characters set gold = 2000000000 where id = c.id;
    learnt := 0;
    for it in
      select s.id from public.skills s
       where s.min_level <= c.level and coalesce(s.tome, false) = false
         and ((s.scope = 'class' and s.class = c.class) or (s.role is not null and s.role = c.role) or (s.subclass is not null and s.subclass = c.subclass))
         and not exists (select 1 from public.character_skills k where k.character_id = c.id and k.skill_id = s.id)
       order by s.min_level, s.sort, s.id limit 24
    loop
      e := public.lab_try(p_user, 'learn_skill', jsonb_build_object('p_skill', it.id));
      if e is null then learnt := learnt + 1; end if;
    end loop;
    mx := public.skill_slots(c.level);
    for it in
      select k.skill_id from public.character_skills k join public.skills s on s.id = k.skill_id
       where k.character_id = c.id and not k.equipped order by s.min_level desc, s.sort limit 12
    loop
      exit when (select count(*) from public.character_skills where character_id = c.id and equipped) >= mx;
      perform public.lab_try(p_user, 'equip_skill', jsonb_build_object('p_skill', it.skill_id, 'p_equip', true));
    end loop;
    update public.characters set gold = least(gold0, 2000000000) where id = c.id;
  end if;

  if p_set ? 'gold' then
    update public.characters set gold = least(greatest(coalesce((p_set ->> 'gold')::bigint, 0), 0), 2000000000) where id = c.id;
  end if;

  if jsonb_typeof(p_set -> 'items') = 'array' then
    for j in select * from jsonb_array_elements(p_set -> 'items') loop
      begin
        perform public.admin_give_item(c.id, j ->> 'id', coalesce((j ->> 'count')::int, 1), true, coalesce(j ->> 'quality', 'normal'),
                                       nullif(j ->> 'rarity', ''), coalesce((j ->> 'enchanted')::boolean, false), '{}'::jsonb);
      exception when others then get stacked diagnostics e = message_text; notes := notes || to_jsonb(format('item %s: %s', j ->> 'id', e)); end;
    end loop;
  end if;
  if jsonb_typeof(p_set -> 'consumables') = 'array' then
    for j in select * from jsonb_array_elements(p_set -> 'consumables') loop
      begin perform public.admin_give_consumable(c.id, j ->> 'id', coalesce((j ->> 'qty')::int, 1));
      exception when others then get stacked diagnostics e = message_text; notes := notes || to_jsonb(format('%s: %s', j ->> 'id', e)); end;
    end loop;
  end if;
  if jsonb_typeof(p_set -> 'resources') = 'array' then
    for j in select * from jsonb_array_elements(p_set -> 'resources') loop
      begin perform public.admin_give_resource(c.id, j ->> 'id', coalesce((j ->> 'qty')::int, 1));
      exception when others then get stacked diagnostics e = message_text; notes := notes || to_jsonb(format('%s: %s', j ->> 'id', e)); end;
    end loop;
  end if;

  -- place: {"zone": "<id>" or "$me", "spot": "<city spot>"}: the hero simply stands there
  if p_set ? 'place' then
    v := coalesce(p_set -> 'place' ->> 'zone', p_set ->> 'place');
    v_spot := p_set -> 'place' ->> 'spot';
    if v = '$me' then v := me.location; v_spot := me.city_spot; end if;
    select * into z from public.zones where id = v;
    if z.id is null then notes := notes || to_jsonb(format('unknown place %s', coalesce(v, '?')));
    elsif exists (select 1 from public.battles where character_id = c.id and status = 'active') then
      notes := notes || to_jsonb('is in a fight (tick "Free first")'::text);
    else
      if v_spot is not null and not exists (select 1 from public.city_spots s where s.id = v_spot and s.city = z.id) then v_spot := null; end if;
      update public.characters set location = z.id, action = null, action_zone = null, action_ends_at = null,
             walk_to = null, route = '{}', walk_route = '{}', road_from = null, road_ambush_at = null, road_ambush_monster = null,
             travel_left = null, seen_at = now(),
             discovered = case when z.id = any (discovered) then discovered else array_append(discovered, z.id) end
       where id = c.id;
      -- (arriving in a city puts a hero at its gate; the spot is set after that)
      update public.characters set city_spot = v_spot where id = c.id and city_spot is distinct from v_spot;
    end if;
  end if;

  if coalesce((p_set ->> 'heal')::boolean, false) then
    perform public.set_hp(c.id, (select max_hp from public.char_stats(c.id)));
    begin perform public.admin_fill_mana(c.id); exception when others then null; end;
  end if;
  if p_set ? 'hp_pct' then
    perform public.set_hp(c.id, greatest(0, ((select max_hp from public.char_stats(c.id)) * least(greatest((p_set ->> 'hp_pct')::numeric, 0), 100) / 100)::int));
  end if;
  return notes;
end $$;
revoke all on function public.lab_setup_one(uuid, uuid, jsonb, int, public.characters) from public, anon, authenticated;

-- Mass set-up of bots. The admin's own hero may be in the list too (to give yourself the same kit).
create or replace function public.lab_setup(p_bots uuid[], p_set jsonb, p_opts jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare who text := public.lab_check(); me public.characters; r record; res jsonb := '[]'::jsonb; notes jsonb; msg text;
  v_off int := coalesce((p_opts ->> 'offset')::int, 0); n int := 0; v_id uuid; i int := 0;
begin
  if coalesce(array_length(p_bots, 1), 0) > 60 then
    raise exception 'At most 60 heroes per set-up' using detail = public.err_ev('e_lab_too_many_setup', '[]'::jsonb);
  end if;
  select * into me from public.characters where user_id = auth.uid();
  perform set_config('lab.quiet', '1', true);
  foreach v_id in array coalesce(p_bots, '{}') loop
    i := i + 1; notes := null; msg := null;
    select b.user_id as user_id, c.id as cid, c.name as name into r
      from public.characters c left join public.lab_bots b on b.character_id = c.id
     where c.id = v_id and (b.character_id is not null or c.id = me.id);
    continue when r.cid is null;
    begin
      notes := public.lab_setup_one(r.cid, coalesce(r.user_id, case when r.cid = me.id then me.user_id end), p_set, v_off + i, me);
    exception when others then
      get stacked diagnostics msg = message_text;
    end;
    n := n + 1;
    res := res || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('id', r.cid, 'name', r.name,
      'ok', msg is null and coalesce(jsonb_array_length(notes), 0) = 0, 'err', coalesce(msg, nullif(array_to_string(array(select jsonb_array_elements_text(notes)), '; '), '')))));
  end loop;
  perform set_config('lab.quiet', '', true);
  if not coalesce((p_opts ->> 'quiet')::boolean, false) then
    perform public.lab_note(who, 'lab_setup', format('%s heroes: %s', n, left(p_set::text, 240)));
  end if;
  return res;
end $$;
revoke all on function public.lab_setup(uuid[], jsonb, jsonb) from public, anon;
grant execute on function public.lab_setup(uuid[], jsonb, jsonb) to authenticated;

-- ---- making and removing bots ------------------------------------------------------------------------------

-- Makes p_count bots (at most 25 per call). p_opts: name = start of their names ("Bot" gives Bot_001...),
-- squad = a label to pick them by later, set = what lab_setup_one understands (default: beside the admin).
create or replace function public.lab_spawn(p_count int, p_opts jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare who text := public.lab_check(); me public.characters; base text := coalesce(nullif(p_opts ->> 'name', ''), 'Bot');
  v_squad text := left(coalesce(p_opts ->> 'squad', ''), 24); st jsonb := coalesce(p_opts -> 'set', '{}'::jsonb);
  sub text := current_setting('request.jwt.claim.sub', true); cl text := current_setting('request.jwt.claims', true);
  have int; cap int; num int; nm text; uid uuid; cid uuid; res jsonb := '[]'::jsonb; notes jsonb; col text; made int := 0; v_off int := coalesce((p_opts ->> 'offset')::int, 0);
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
      nm := base || '_' || lpad(num::text, 3, '0');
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
    perform public.lab_note(who, 'lab_spawn', format('made %s test heroes (%s...)', made, base));
  end if;
  return res;
end $$;
revoke all on function public.lab_spawn(int, jsonb) from public, anon;
grant execute on function public.lab_spawn(int, jsonb) to authenticated;

-- Removes bots for good: the hero, its account and everything it owned. A guild left with nobody goes too.
create or replace function public.lab_remove(p_bots uuid[]) returns int
language plpgsql security definer set search_path = public as $$
declare who text := public.lab_check(); r record; n int := 0; guilds uuid[];
begin
  select array_agg(distinct gm.guild_id) into guilds from public.guild_members gm where gm.character_id = any (p_bots)
     and exists (select 1 from public.lab_bots b where b.character_id = gm.character_id);
  for r in select * from public.lab_pick(p_bots) loop
    perform public.lab_try((r.bot).user_id, 'party_leave', '{}'::jsonb);
    perform public.lab_unhook((r.hero).id);
    delete from auth.users where id = (r.bot).user_id;
    delete from public.characters where id = (r.hero).id;
    n := n + 1;
  end loop;
  delete from public.guilds g where g.id = any (coalesce(guilds, '{}')) and not exists (select 1 from public.guild_members m where m.guild_id = g.id);
  perform public.lab_note(who, 'lab_remove', format('removed %s test heroes', n));
  return n;
end $$;
revoke all on function public.lab_remove(uuid[]) from public, anon;
grant execute on function public.lab_remove(uuid[]) to authenticated;

-- ---- seeing them -------------------------------------------------------------------------------------------

-- What the lab screen needs to open: is the lab on here, how many bots, who is asking and where they stand.
-- Answers {on: false} to anyone who may not use it, without an error.
create or replace function public.lab_info() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.characters;
begin
  if not public.is_admin() or not public.lab_on() then return jsonb_build_object('on', false); end if;
  select * into me from public.characters where user_id = auth.uid();
  return jsonb_build_object('on', true,
    'bots', (select count(*) from public.lab_bots), 'max_bots', (select max_bots from public.lab_switch),
    'me', case when me.id is null then null else jsonb_build_object('id', me.id, 'name', me.name, 'location', me.location,
            'city_spot', me.city_spot, 'side', me.side, 'level', me.level,
            'guild', (select guild_id from public.guild_members where character_id = me.id)) end);
end $$;
revoke all on function public.lab_info() from public, anon;
grant execute on function public.lab_info() to authenticated;

-- Every bot with what it is doing right now.
create or replace function public.lab_list() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.lab_check();
  return coalesce((select jsonb_agg(x order by x.n) from (
    select c.id, c.name, b.n, b.squad, c.level, c.class, c.role, c.subclass, c.race, c.side, c.gold,
           c.location, z.name as location_name, c.city_spot, c.action, c.action_ends_at, c.auto_monster,
           c.hp, c.seen_at, b.last,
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

-- One bot in full: what its own game screen would show (its whole state), for looking closer.
create or replace function public.lab_peek(p_bot uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare b public.lab_bots; ans jsonb; msg text;
  sub text := current_setting('request.jwt.claim.sub', true); cl text := current_setting('request.jwt.claims', true);
begin
  perform public.lab_check();
  select * into b from public.lab_bots where character_id = p_bot;
  if b.character_id is null then raise exception 'That is not a test hero' using detail = public.err_ev('e_lab_not_bot', '[]'::jsonb); end if;
  begin
    perform public.lab_wear(b.user_id);
    perform public.play_tidy();
    ans := public.get_my_state()::jsonb;
  exception when others then
    get stacked diagnostics msg = message_text;
  end;
  perform public.lab_unwear(sub, cl);
  perform public.play_tidy();
  if msg is not null then raise exception '%', msg; end if;
  return ans;
end $$;
revoke all on function public.lab_peek(uuid) from public, anon;
grant execute on function public.lab_peek(uuid) to authenticated;

-- Every action a player can take, with its arguments: the list behind "any action" in the lab.
create or replace function public.lab_catalog() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.lab_check();
  return coalesce((select jsonb_agg(jsonb_build_object('fn', x.proname, 'ret', x.ret, 'kind', x.kind, 'args', x.args) order by x.proname, x.pronargs) from (
    select p.proname, p.pronargs, format_type(p.prorettype, null) as ret,
           (select r.kind from public.play_rules r where r.fn = p.proname) as kind,
           coalesce((select jsonb_agg(jsonb_build_object('n', p.proargnames[g], 't', format_type((p.proargtypes::oid[])[g - 1], null),
                               'opt', g > p.pronargs - p.pronargdefaults) order by g)
                       from generate_series(1, p.pronargs) g), '[]'::jsonb) as args
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.prorettype <> 'trigger'::regtype
       and p.proname !~ '^(admin_|lab_|play$|play_|tr_)'
       and has_function_privilege('authenticated', p.oid, 'execute')
       and (p.pronargs = 0 or (p.proargnames is not null and p.proargmodes is null))) x), '[]'::jsonb);
end $$;
revoke all on function public.lab_catalog() from public, anon;
grant execute on function public.lab_catalog() to authenticated;

-- ---- acting on their own -----------------------------------------------------------------------------------

-- One step of "autopilot" for every bot in p_bots. p_mode says what they may do (all off by default):
--   answer: true        accept what waits for them: party and guild invites, friend requests, duels, trades
--   duel:   true        act in a live duel or land battle when it is their turn
--   siege:  true        strike the walls of the land they stand in (besiegers) or mend them (defenders) whenever
--                       the siege's own one-minute breath allows
--   fight:  'attack' | 'skills' | 'defend'   take their turn in a fight with monsters (alone or with a party)
--   hunt:   true        start a fight with a monster of the place when they are free and above a third of their health
--   chat:   0..1        chance to say a line in the chat
-- The lab screen calls this every few seconds while an autopilot is running. Returns what each bot did.
create or replace function public.lab_step(p_bots uuid[], p_mode jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r record; res jsonb := '[]'::jsonb; did text[]; e text; x record; c public.characters; bt public.battles; sk text; f public.pvp_fights; idx int;
  style text := coalesce(p_mode ->> 'fight', ''); lines text[] := array['Anyone hunting here?', 'Looking for a party.', 'Selling herbs, cheap.',
    'Where is the smith?', 'That boss hits hard.', 'Good hunting, all.', 'Need a healer for the lair.', 'Who holds this land?', 'Back to town for me.', 'Roads are dark tonight.'];
  mon text; said text;
begin
  perform public.lab_check();
  if coalesce(array_length(p_bots, 1), 0) > 100 then
    raise exception 'At most 100 heroes per order' using detail = public.err_ev('e_lab_too_many', '[]'::jsonb);
  end if;
  for r in select * from public.lab_pick(p_bots) loop
    did := '{}';
    if coalesce((p_mode ->> 'answer')::boolean, false) then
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
      for x in select id from public.pvp_fights where status = 'pending' and target = (r.hero).id loop
        e := public.lab_try((r.bot).user_id, 'pvp_accept', jsonb_build_object('p_id', x.id));
        did := did || coalesce('duel: ' || e, 'accepted a duel');
      end loop;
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
      said := lines[1 + floor(public.rnd() * array_length(lines, 1))::int];
      e := public.lab_try((r.bot).user_id, 'send_chat', jsonb_build_object('p_body', said));
      if e is null then did := did || ('said: ' || said); end if;
    end if;

    if array_length(did, 1) > 0 then
      res := res || jsonb_build_array(jsonb_build_object('id', (r.hero).id, 'name', (r.hero).name, 'did', to_jsonb(did)));
    end if;
  end loop;
  update public.characters set seen_at = now() where id in (select (y.hero).id from public.lab_pick(p_bots) y);
  return res;
end $$;
revoke all on function public.lab_step(uuid[], jsonb) from public, anon;
grant execute on function public.lab_step(uuid[], jsonb) to authenticated;

-- ---- skipping time -----------------------------------------------------------------------------------------

-- Moves every time written inside a JSON value back by p_by (cooldowns and jobs kept as JSON on the hero).
create or replace function public.lab_shift_json(j jsonb, p_by interval) returns jsonb
language plpgsql stable set search_path = public as $$
begin
  case jsonb_typeof(j)
    when 'object' then return coalesce((select jsonb_object_agg(key, public.lab_shift_json(value, p_by)) from jsonb_each(j)), '{}'::jsonb);
    when 'array' then return coalesce((select jsonb_agg(public.lab_shift_json(value, p_by) order by ord) from jsonb_array_elements(j) with ordinality e(value, ord)), '[]'::jsonb);
    when 'string' then
      if j #>> '{}' ~ '^\d{4}-\d\d-\d\d[T ]\d\d:\d\d:\d\d' then
        begin return to_jsonb(((j #>> '{}')::timestamptz - p_by)); exception when others then return j; end;
      end if;
      return j;
    else return j;
  end case;
end $$;
revoke all on function public.lab_shift_json(jsonb, interval) from public, anon, authenticated;

-- "p_secs seconds have passed" for these heroes: every time stored on the hero and on the rows that belong to
-- it (journeys, crafting, cooldowns, effects, invites, letters, auctions...) moves back by p_secs, then the game
-- settles whatever is now over. With p_guild the same happens to the heroes' guilds (building works, sieges).
-- Works on bots and on the admin's own hero. Chat and journals keep their times.
create or replace function public.lab_warp(p_ids uuid[], p_secs int, p_guild boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare who text := public.lab_check(); me public.characters; ids uuid[]; gids uuid[]; iv interval; t record; sets text; conds text; n bigint; total bigint := 0;
  tables int := 0; r record; gconds text;
begin
  if p_secs is null or p_secs < 1 or p_secs > 30 * 86400 then
    raise exception 'Skip between 1 second and 30 days' using detail = public.err_ev('e_lab_warp_range', '[]'::jsonb);
  end if;
  iv := make_interval(secs => p_secs);
  select * into me from public.characters where user_id = auth.uid();
  select array_agg(c.id) into ids from public.characters c
   where c.id = any (coalesce(p_ids, '{}')) and (c.id = me.id or exists (select 1 from public.lab_bots b where b.character_id = c.id));
  if ids is null then return jsonb_build_object('heroes', 0, 'rows', 0); end if;
  if p_guild then
    select array_agg(distinct guild_id) into gids from public.guild_members where character_id = any (ids);
  end if;

  for t in
    select k.conrelid as rel, k.conrelid::regclass::text as tbl, array_agg(distinct a.attname::text) as fks
      from pg_constraint k join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1]
     where k.contype = 'f' and k.confrelid = 'public.characters'::regclass and array_length(k.conkey, 1) = 1
       and k.connamespace = 'public'::regnamespace
       and k.conrelid::regclass::text not in ('lab_bots', 'chat_messages', 'guild_chat', 'party_chat', 'admin_chat', 'adventure_log',
                                              'chat_reports', 'chat_sanctions', 'admin_actions', 'public.lab_bots')
     group by k.conrelid
  loop
    select string_agg(format('%I = %I - $2', a.attname, a.attname), ', ') into sets
      from pg_attribute a where a.attrelid = t.rel and a.atttypid = 'timestamptz'::regtype and a.attnum > 0 and not a.attisdropped and a.attgenerated = '';
    continue when sets is null;
    select string_agg(format('%I = any ($1)', f), ' or ') into conds from unnest(t.fks) f;
    -- a row that also belongs to one of the guilds (a siege has its herald and its guild) moves once, with the guild
    gconds := null;
    if gids is not null then
      select string_agg(format('%I = any ($3)', a.attname), ' or ') into gconds
        from pg_constraint k join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1]
       where k.contype = 'f' and k.confrelid = 'public.guilds'::regclass and array_length(k.conkey, 1) = 1 and k.conrelid = t.rel;
    end if;
    execute format('update %s set %s where (%s) and not coalesce(%s, false)', t.tbl, sets, conds, coalesce(gconds, 'false')) using ids, iv, gids;
    get diagnostics n = row_count;
    total := total + n; tables := tables + 1;
  end loop;

  update public.characters c set
    hp_updated_at = hp_updated_at - iv, mana_updated_at = mana_updated_at - iv,
    action_ends_at = action_ends_at - iv, action_started_at = action_started_at - iv,
    last_boss_hit = last_boss_hit - iv, last_chat_at = last_chat_at - iv, road_ambush_at = road_ambush_at - iv,
    free_respec_until = free_respec_until - iv, side_since = side_since - iv, muted_until = muted_until - iv,
    banned_until = banned_until - iv, pvp_safe_until = pvp_safe_until - iv, feast_until = feast_until - iv,
    wanted_until = wanted_until - iv, escort_until = escort_until - iv, prowl_at = prowl_at - iv, watch_at = watch_at - iv,
    ward_until = ward_until - iv,
    boss_cds = public.lab_shift_json(boss_cds, iv), field_cd = public.lab_shift_json(field_cd, iv),
    craft_job = public.lab_shift_json(craft_job, iv), gather_run = public.lab_shift_json(gather_run, iv)
   where c.id = any (ids);

  if p_guild then
    if gids is not null then
      for t in
        select k.conrelid as rel, k.conrelid::regclass::text as tbl, array_agg(distinct a.attname::text) as fks
          from pg_constraint k join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1]
         where k.contype = 'f' and k.confrelid = 'public.guilds'::regclass and array_length(k.conkey, 1) = 1
           and k.connamespace = 'public'::regnamespace
           and k.conrelid::regclass::text not in ('guild_chat', 'guild_members')
         group by k.conrelid
      loop
        select string_agg(format('%I = %I - $2', a.attname, a.attname), ', ') into sets
          from pg_attribute a where a.attrelid = t.rel and a.atttypid = 'timestamptz'::regtype and a.attnum > 0 and not a.attisdropped and a.attgenerated = '';
        continue when sets is null;
        select string_agg(format('%I = any ($1)', f), ' or ') into conds from unnest(t.fks) f;
        execute format('update %s set %s where %s', t.tbl, sets, conds) using gids, iv;
        get diagnostics n = row_count;
        total := total + n; tables := tables + 1;
      end loop;
    end if;
  end if;

  -- let the game settle what is over now (arrive, finish the craft, heal up...) for the bots; the admin's own
  -- screen does that for the admin's hero
  for r in select * from public.lab_pick(ids) loop
    perform public.lab_try((r.bot).user_id, 'sync', '{}'::jsonb);
  end loop;
  update public.characters set seen_at = now() where id in (select (x.hero).id from public.lab_pick(ids) x);
  perform public.lab_note(who, 'lab_warp', format('%s heroes skipped %s seconds%s', array_length(ids, 1), p_secs, case when p_guild then ' (with their guilds)' else '' end));
  return jsonb_build_object('heroes', array_length(ids, 1), 'rows', total, 'tables', tables);
end $$;
revoke all on function public.lab_warp(uuid[], int, boolean) from public, anon;
grant execute on function public.lab_warp(uuid[], int, boolean) to authenticated;

-- ---- saved scenarios ---------------------------------------------------------------------------------------

create or replace function public.lab_scenarios() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.lab_check();
  return coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'about', s.about, 'steps', s.steps, 'made_by', s.made_by, 'updated_at', s.updated_at) order by lower(s.name))
                     from public.lab_scenarios s), '[]'::jsonb);
end $$;
revoke all on function public.lab_scenarios() from public, anon;
grant execute on function public.lab_scenarios() to authenticated;

create or replace function public.lab_scenario_save(p_name text, p_about text, p_steps jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare who text := public.lab_check(); nm text := btrim(coalesce(p_name, '')); sid bigint;
begin
  if length(nm) < 2 or length(nm) > 60 then
    raise exception 'Give the scenario a name of 2 to 60 characters' using detail = public.err_ev('e_lab_scenario_name', '[]'::jsonb);
  end if;
  if jsonb_typeof(p_steps) <> 'array' or jsonb_array_length(p_steps) < 1 or jsonb_array_length(p_steps) > 200 then
    raise exception 'A scenario has 1 to 200 steps' using detail = public.err_ev('e_lab_scenario_steps', '[]'::jsonb);
  end if;
  insert into public.lab_scenarios (name, about, steps, made_by) values (nm, left(coalesce(p_about, ''), 300), p_steps, who)
  on conflict (name) do update set about = excluded.about, steps = excluded.steps, made_by = excluded.made_by, updated_at = now()
  returning id into sid;
  return sid;
end $$;
revoke all on function public.lab_scenario_save(text, text, jsonb) from public, anon;
grant execute on function public.lab_scenario_save(text, text, jsonb) to authenticated;

create or replace function public.lab_scenario_delete(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.lab_check();
  delete from public.lab_scenarios where id = p_id;
end $$;
revoke all on function public.lab_scenario_delete(bigint) from public, anon;
grant execute on function public.lab_scenario_delete(bigint) to authenticated;

-- ---- room to work -------------------------------------------------------------------------------------------

-- A request from a logged-in player is cut off after 8 seconds on the hosted servers, and making a few fully
-- kitted heroes on a small, cold database takes longer than that. The API applies a time limit written on a
-- function to the request that calls it, so the lab's heavy calls get more room; players' calls keep theirs.
alter function public.lab_spawn(int, jsonb) set statement_timeout = '55s';
alter function public.lab_setup(uuid[], jsonb, jsonb) set statement_timeout = '55s';
alter function public.lab_as(uuid[], text, jsonb, jsonb) set statement_timeout = '55s';
alter function public.lab_step(uuid[], jsonb) set statement_timeout = '55s';
alter function public.lab_warp(uuid[], int, boolean) set statement_timeout = '55s';
alter function public.lab_remove(uuid[]) set statement_timeout = '55s';

-- ---- a bug the first bots ran into -------------------------------------------------------------------------

-- A hero whose attribute is below zero (a Hrim arcanist has -1 Dexterity) was refused every item with
-- "You need 0 Dexterity": a requirement of nothing can never be unmet.
create or replace function public.gear_req_error(cid uuid, t public.item_templates) returns text
language plpgsql stable security definer set search_path = public as $$
declare s record; miss text[] := '{}';
begin
  select * into s from public.char_stats(cid);
  if t.req_str > 0 and t.req_str > s.str then miss := miss || format('%s Strength', t.req_str); end if;
  if t.req_agi > 0 and t.req_agi > s.agi then miss := miss || format('%s Agility', t.req_agi); end if;
  if t.req_dex > 0 and t.req_dex > s.dex then miss := miss || format('%s Dexterity', t.req_dex); end if;
  if t.req_int > 0 and t.req_int > s.intellect then miss := miss || format('%s Intellect', t.req_int); end if;
  if t.prof is not null and public.prof_level(cid, t.prof) < t.prof_level then
    miss := miss || format('%s %s', (select name from public.proficiencies where id = t.prof), t.prof_level);
  end if;
  if cardinality(miss) = 0 then return null; end if;
  return format('You need %s for the %s', array_to_string(miss, ' and '), t.name);
end $$;

-- ---- Ukrainian for the v0.31.2 patch notes (the lab itself is an English-only staff tool) --------------------
with t(k, uk, src) as (values
  ('The test lab', 'Тестова лабораторія', 'The test lab'),
  ('Fixed: a hero with an attribute below zero (a Hrim arcanist''s Dexterity, for one) was refused every piece of gear with the message "You need 0 Dexterity". Gear that asks for none of an attribute can always be worn now.', 'Виправлено: герой з характеристикою нижче нуля (наприклад, арканіст із расовим штрафом до Вправності) не міг одягнути жодної речі та бачив повідомлення «Потрібно 0 Вправності». Спорядження, яке не вимагає певної характеристики, тепер можна носити завжди.', 'Fixed: a hero with an attribute below zero (a Hrim arcanist''s Dexterity, for one) was refused every piece of gear with the message "You need 0 Dexterity". Gear that asks for none of an attribute can always be worn now.'),
  ('Behind the scenes: the team has a test lab on the testers'' server. Whole crowds of test heroes can be made in seconds and sent through parties, duels, trades, guilds and fights, so new features get tried far more thoroughly before they reach you.', 'За лаштунками: команда отримала тестову лабораторію на сервері тестувальників. Цілі натовпи тестових героїв створюються за секунди і проходять через загони, дуелі, обміни, гільдії та бої, тож нові можливості перевіряються значно ретельніше, перш ніж потраплять до вас.', 'Behind the scenes: the team has a test lab on the testers'' server. Whole crowds of test heroes can be made in seconds and sent through parties, duels, trades, guilds and fights, so new features get tried far more thoroughly before they reach you.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.31.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
