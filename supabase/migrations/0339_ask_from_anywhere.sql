-- Guilds that are easy to find, and requests that end.
--
--   1. guild_request() works from everywhere: asking to join, and joining an open guild. Founding stays at a Guild hall. A guild that does not
--      take heroes of this side says so at once, and what reaches the leader unasked goes through contact_gate() like every other request.
--   2. guild_join_now() holds the row of the guild while somebody joins: a guild never has more members than guild_max_members(), and whoever joins
--      in the moment its last member leaves reads that the guild is gone.
--   3. guild_list() says on which day somebody of a guild was here last, and names the guilds of this week first. my_guild() says it of every member. A day, never an hour.
--   4. A request nobody answers falls away after guild_ask_days() days (the hourly sweep), and the hero reads it in the journal.
--
-- It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---- 1. Asking from everywhere
create or replace function public.guild_ask_days() returns integer language sql immutable set search_path to 'public' as $$ select 7 $$;
revoke all on function public.guild_ask_days() from public, anon, authenticated;

create or replace function public.guild_request(p_guild uuid) returns text
 language plpgsql security definer set search_path to 'public'
as $function$
declare c public.characters := public.my_hero(); g public.guilds; boss uuid;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if exists (select 1 from public.guild_members where character_id = c.id) then raise exception 'Leave your guild first' using detail = public.err_ev('e_leave_guild_first', '[]'::jsonb); end if;
  select * into g from public.guilds where id = p_guild;
  if g.id is null then raise exception 'No such guild' using detail = public.err_ev('e_no_such_guild', '[]'::jsonb); end if;
  if g.open then
    perform public.guild_join_now(c.id, g.id);
    return 'joined';
  end if;
  if not public.guild_side_ok(g.id, c.id) then
    raise exception '% only takes heroes of %', g.name, (select s.name from public.sides s where s.id = g.side)
      using detail = public.err_ev('e_guild_other_side', jsonb_build_array(g.name, (select s.name from public.sides s where s.id = g.side)));
  end if;
  if exists (select 1 from public.guild_requests where character_id = c.id and guild_id = g.id) then
    raise exception 'You already asked to join %', g.name using detail = public.err_ev('e_already_asked_join', jsonb_build_array(g.name));
  end if;
  if (select count(*) from public.guild_requests where character_id = c.id) >= 3 then
    raise exception 'You can ask at most 3 guilds at once. Withdraw a request first' using detail = public.err_ev('e_can_ask_at_most', '[]'::jsonb);
  end if;
  select m.character_id into boss from public.guild_members m where m.guild_id = g.id and m.rank = 'leader';
  if public.blocked_between(c.id, boss) then raise exception 'You can''t contact % (blocked)', g.name using detail = public.err_ev('e_blocked_hero', jsonb_build_array(g.name)); end if;
  insert into public.guild_requests (character_id, guild_id) values (c.id, g.id);
  if boss is null or public.contact_gate(c.id, boss, g.name, 'guild_ask') then
    perform public.guild_note(g.id, format('%s (level %s) asks to join.', c.name, c.level));
  end if;
  return 'asked';
end $function$;

-- ---- 2. One at a time through the door
select pg_temp.patch('public.guild_join_now(uuid,uuid)'::regprocedure, $a$begin
  if not public.guild_side_ok($a$, $b$begin
  perform 1 from public.guilds where id = p_guild for no key update;   /* v0339: its last member may be leaving, others may be joining */
  if not found then raise exception 'No such guild' using detail = public.err_ev('e_no_such_guild', '[]'::jsonb); end if;
  if not public.guild_side_ok($b$);
select pg_temp.patch('public.guild_join_now(uuid,uuid)'::regprocedure, $a$values (p_char, p_guild, 'member');$a$, $b$values (p_char, p_guild, 'member') on conflict (character_id) do nothing;
  if not found then
    select name into who from public.characters where id = p_char;
    raise exception '% is already in a guild', who using detail = public.err_ev('e_already_in_guild', jsonb_build_array(who));
  end if;$b$);

-- ---- 3. Who was here last, and when
create or replace function public.guild_list(p_search text default ''::text) returns jsonb
 language plpgsql stable security definer set search_path to 'public'
as $function$
declare s text := lower(btrim(coalesce(p_search, '')));
begin
  return (with rolls as (
      select m.guild_id, count(*) as n, round(avg(c.level)) as lvl, max(c.name) filter (where m.rank = 'leader') as boss, max(greatest(v.last_at, c.seen_at)) as seen
        from public.guild_members m join public.characters c on c.id = m.character_id left join public.hero_visits v on v.character_id = c.id group by m.guild_id),
    hits as (
      select g.*, coalesce(r.n, 0) as n, r.lvl, r.boss, r.seen, coalesce(r.seen > now() - interval '7 days', false) as living
        from public.guilds g left join rolls r on r.guild_id = g.id
       where s = '' or strpos(lower(g.name), s) > 0 or strpos(lower(g.tag), s) > 0
       order by living desc, n desc, g.name limit 100)
    select coalesce(jsonb_agg(jsonb_build_object(
        'id', h.id, 'name', h.name, 'tag', h.tag, 'motto', h.motto, 'color', h.color, 'open', h.open,
        'created_at', h.created_at, 'side', h.side, 'independent', h.independent,
        'members', h.n, 'max_members', public.guild_max_members(), 'leader', h.boss, 'avg_level', h.lvl,
        'seen', (h.seen at time zone 'utc')::date,
        'lands', (select coalesce(jsonb_agg(r.name order by r.sort), '[]'::jsonb) from public.regions r where r.owner_kind = 'guild' and r.owner_ref = h.id::text))
      order by h.living desc, h.n desc, h.name), '[]'::jsonb) from hits h);
end $function$;

select pg_temp.patch('public.my_guild()'::regprocedure, $a$'rank', gm.rank, 'joined_at', gm.joined_at)$a$,
  $b$'rank', gm.rank, 'joined_at', gm.joined_at, 'seen', (greatest(v.last_at, x.seen_at) at time zone 'utc')::date)   /* v0339: a day, no hour */$b$);
select pg_temp.patch('public.my_guild()'::regprocedure, $a$join public.characters x on x.id = gm.character_id where gm.guild_id = g.id),$a$,
  $b$join public.characters x on x.id = gm.character_id left join public.hero_visits v on v.character_id = x.id where gm.guild_id = g.id),$b$);
select pg_temp.patch('public.my_guild()'::regprocedure, $a$'created_at', r.created_at) order by r.created_at), '[]'::jsonb)
                       from public.guild_requests r join public.guilds g2$a$, $b$'created_at', r.created_at, 'until', r.created_at + make_interval(days => public.guild_ask_days())) order by r.created_at), '[]'::jsonb)
                       from public.guild_requests r join public.guilds g2$b$);

-- ---- 4. Requests that nobody answers
create or replace function public.guild_requests_fade(p_max integer default 500) returns setof uuid
 language plpgsql security definer set search_path to 'public'
as $function$
declare r record; quiet int; fits boolean;
begin
  for r in delete from public.guild_requests q using public.guilds g
            where g.id = q.guild_id and (q.character_id, q.guild_id) in (
              select x.character_id, x.guild_id from public.guild_requests x
               where x.created_at < now() - make_interval(days => public.guild_ask_days()) or not public.guild_side_ok(x.guild_id, x.character_id)
               order by x.created_at limit p_max)
           returning q.character_id, q.guild_id, g.name loop
    fits := public.guild_side_ok(r.guild_id, r.character_id);
    select extract(day from now() - max(greatest(v.last_at, c.seen_at)))::int into quiet
      from public.guild_members m join public.characters c on c.id = m.character_id left join public.hero_visits v on v.character_id = c.id where m.guild_id = r.guild_id;
    perform public.write_log(r.character_id, 'info', case
      when not fits then format('%s only takes heroes of its own side. Your request to join is withdrawn.', r.name)
      when quiet >= public.guild_ask_days() then format('Nobody of %s has been seen for %s days. Your request to join is withdrawn.', r.name, quiet)
      else format('%s did not answer in %s days. Your request to join is withdrawn.', r.name, public.guild_ask_days()) end);
    return next r.character_id;
  end loop;
end $function$;
revoke all on function public.guild_requests_fade(integer) from public, anon, authenticated;

select pg_temp.patch('public.retention_sweep(integer)'::regprocedure, $a$    ['auctions', $q$delete from$a$,
  $b$    ['guild_requests', $q$select * from public.guild_requests_fade($1)$q$],   /* v0339 */
    ['auctions', $q$delete from$b$);
