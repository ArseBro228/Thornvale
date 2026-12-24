-- v0.40.7: what is yours is worth what it says.
--   1. The stake of a fight between parties binds the two who agreed to it, and nobody else.
--   2. The record of a batch is written by the batch itself; an account keeps a bounded number of them.
--   3. Questions wait for no action and have seats of their own.
--   4. Parcels of a post that is torn down move to the nearest city.
--   5. The mailbox reads the list of posts once.
--   6. The duel ladder finds its duellists once.
--   7. Helpers for the server alone are not callable from outside; helpers nothing calls are gone.
--   8. "Possible upgrades" weighs every line of a piece, and in doubt the piece stays.
--   9. The gold a tool saves is a share of the gold paid; the bench names the pieces it made.
--  10. A reforge and a vault answer to what the screen showed.
--  11. What is made of wood comes apart into wood.
-- Every step can be run again. Old clients keep working: new arguments have defaults.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. Stakes. The challenger and the one who accepts put the gold up, and the one of them who stands on the winning side
--    takes it all. Their parties fight for honour. A fight that began before this migration has no 'stakers' in its state:
--    everybody in it paid, and everybody in it is paid by the rule it began with.
-- ------------------------------------------------------------------------------------------------
create or replace function public.pvp_stakers(p public.pvp_fights)
 returns uuid[]
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case when p.state -> 'stakers' is null then p.side_a || p.side_b
              else (select array_agg(x::uuid) from jsonb_array_elements_text(p.state -> 'stakers') x) end
$function$;
revoke all on function public.pvp_stakers(public.pvp_fights) from public, anon, authenticated;

select pg_temp.patch('public.pvp_challenge(uuid, integer)', $a$if st > 0 and exists (select 1 from public.characters where id = any(a) and gold < st) then
    raise exception 'Everyone on your side needs % gold for that stake', st using detail = public.err_ev('e_everyone_on_side_needs', jsonb_build_array(st));$a$,
$b$if st > 0 and c.gold < st then   /* v0407 only the two who agree pay */
    raise exception 'You need % gold for that stake', st using detail = public.err_ev('e_need_gold_for_that_stake', jsonb_build_array(st));$b$);
select pg_temp.patch('public.pvp_challenge(uuid, integer)', $a$case when cardinality(b) > 1 then
      case when st > 0 then format('%s challenges your party to a fight for %s gold each! Answer under "Heroes here" within 3 minutes.', public.pvp_names(a), st)
           else format('%s challenges your party to a fight! Answer under "Heroes here" within 3 minutes.', public.pvp_names(a)) end$a$,
$b$case when st > 0 and cardinality(a) + cardinality(b) > 2 then   /* v0407 */
      case when cardinality(b) > 1 then format('%s challenges your party to a fight! %s and you stake %s gold each, the others fight for honour. Answer under "Heroes here" within 3 minutes.', public.pvp_names(a), c.name, st)
           else format('%s challenges you to a fight! %s and you stake %s gold each, the others fight for honour. Answer under "Heroes here" within 3 minutes.', public.pvp_names(a), c.name, st) end
    when cardinality(b) > 1 then
      format('%s challenges your party to a fight! Answer under "Heroes here" within 3 minutes.', public.pvp_names(a))$b$);

select pg_temp.patch('public.pvp_accept(bigint)', $a$  -- Sides are taken again now$a$,
$b$  perform public.heroes_lock(p.side_a || public.pvp_side(c.id));   /* v0407 */
  -- Sides are taken again now$b$);
select pg_temp.patch('public.pvp_accept(bigint)', $a$  if p.stake > 0 and exists (select 1 from public.characters where (id = any(a) or id = any(b)) and gold < p.stake) then
    raise exception 'Someone in the fight no longer has % gold for the stake', p.stake using detail = public.err_ev('e_someone_in_fight_no', jsonb_build_array(p.stake));
  end if;
  if p.stake > 0 then
    update public.characters set gold = gold - p.stake where id = any(a) or id = any(b);
  end if;$a$,
$b$  if p.stake > 0 then   /* v0407 the challenger and the one who accepts, nobody else */
    if (select gold from public.characters where id = c.id) < p.stake then
      raise exception 'You need % gold for that stake', p.stake using detail = public.err_ev('e_need_gold_for_that_stake', jsonb_build_array(p.stake));
    end if;
    if (select gold from public.characters where id = p.challenger) < p.stake then
      raise exception 'The challenger no longer has % gold for the stake', p.stake using detail = public.err_ev('e_challenger_no_longer_has', jsonb_build_array(p.stake));
    end if;
    update public.characters set gold = gold - p.stake where id in (p.challenger, c.id);
  end if;$b$);
select pg_temp.patch('public.pvp_accept(bigint)', $a$  b := public.pvp_side(c.id);$a$, $b$  b := public.pvp_side(c.id);
  -- v0407: a party may have changed since the challenge; every hero stands on one side
  a := array(select x from unnest(a) with ordinality u(x, n) where x = p.challenger or x <> all(b) order by n);
  b := array(select x from unnest(b) with ordinality u(x, n) where x <> all(a) order by n);$b$);
select pg_temp.patch('public.pvp_accept(bigint)', $a$'dist', d, 'actor', null);$a$, $b$'dist', d, 'actor', null, 'stakers', to_jsonb(array[p.challenger, c.id]));$b$);
select pg_temp.patch('public.pvp_accept(bigint)', $a$case when p.stake > 0 then format(' %s gold each is on the line.', p.stake) else '' end));$a$,
$b$case when p.stake > 0 and duel then format(' %s gold each is on the line.', p.stake) else '' end));
  if p.stake > 0 and not duel then   /* v0407 */
    p := public.pvp_say(p, 'info', format('%s and %s stake %s gold each. The others fight for honour.', public.pvp_names(array[p.challenger]), c.name, p.stake));
  end if;$b$);

select pg_temp.patch('public.pvp_finish_v0204(public.pvp_fights, text)', $a$losers uuid[]; pot bigint;$a$, $b$losers uuid[]; payees uuid[]; pot bigint;$b$);
select pg_temp.patch('public.pvp_finish_v0204(public.pvp_fights, text)', $a$pot := p.stake::bigint * cardinality(ids);$a$, $b$pot := p.stake::bigint * cardinality(public.pvp_stakers(p));   /* v0407 */$b$);
select pg_temp.patch('public.pvp_finish_v0204(public.pvp_fights, text)', $a$set gold = gold + p.stake where id = any(ids); end if;$a$, $b$set gold = gold + p.stake where id = any(public.pvp_stakers(p)); end if;$b$);
select pg_temp.patch('public.pvp_finish_v0204(public.pvp_fights, text)', $a$      share := pot / cardinality(winners);
      update public.characters set gold = least(2000000000, gold::bigint + share)::int where id = any(winners);
    end if;$a$, $b$      payees := (select array_agg(u) from unnest(winners) u where u = any(public.pvp_stakers(p)));   /* v0407 */
      share := pot / cardinality(payees);
      update public.characters set gold = least(2000000000, gold::bigint + share)::int where id = any(payees);
    end if;$b$);
select pg_temp.patch('public.pvp_finish_v0204(public.pvp_fights, text)', $a$case when pot > 0 then format(' The pot of %s gold is theirs.', pot) else '' end));$a$,
$b$case when pot > 0 and cardinality(payees) < cardinality(winners) then format(' The pot of %s gold goes to %s.', pot, public.pvp_names(payees))
           when pot > 0 then format(' The pot of %s gold is theirs.', pot) else '' end));$b$);

-- Who put gold up (hero ids), for the ring.
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', $a$'stake', p.stake, 'winner'$a$, $b$'stake', p.stake, 'stakers', case when p.stake > 0 then to_jsonb(public.pvp_stakers(p)) end, 'winner'$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. The record of a batch with actions (SRV-03). It is written by the batch itself and by nothing else, and an account keeps
--    its newest fifty, two megabytes at most: a lost answer is asked for again within seconds.
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.play_begin(text, text, bigint, bigint, integer, text)', $a$    update public.play_state set inst = p_inst, seq = p_seq where user_id = uid;$a$,
$b$    update public.play_state set inst = p_inst, seq = p_seq where user_id = uid;
    perform set_config('play.key', p_key, true);   /* v0407 only this batch may write its record: play_end() */$b$);

create or replace function public.play_end(p_key text, p_fp text, p_acks jsonb)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare uid uuid := auth.uid();
begin
  if uid is null or p_key is null or current_setting('play.key', true) is distinct from p_key then return; end if;
  -- play() cuts each of its 24 answers at 8,000 characters. More than that is not one of its records.
  if length(p_fp) <> 32 or length(p_acks::text) > 300000 then return; end if;
  insert into public.play_done (user_id, key, fp, acks) values (uid, p_key, p_fp, p_acks)
  on conflict (user_id, key) do nothing;
  delete from public.play_done d using (
    select o.key, row_number() over w as n, sum(pg_column_size(o.acks)) over w as size
      from public.play_done o where o.user_id = uid window w as (order by o.at desc, o.key = p_key desc, o.key)) o
   where d.user_id = uid and d.key = o.key and o.n > 1 and (o.n > 50 or o.size > 2000000);
end $function$;

-- ------------------------------------------------------------------------------------------------
-- 3. Questions do not wait for actions (SRV-04). A batch that changes nothing takes one of four seats of its own; a fifth at the same moment is told to
--    come back. Each seat counts its requests in a row that nobody else writes. Actions still run one after another:
--    that is account_queue(), and play_begin() behind it.
-- ------------------------------------------------------------------------------------------------
create unlogged table if not exists public.play_reads (
  user_id uuid not null references auth.users on delete cascade,
  seat smallint not null,
  win timestamptz not null default now(),
  calls integer not null default 0,
  reqs integer not null default 0,
  primary key (user_id, seat)
);
alter table public.play_reads enable row level security;     -- no policy: only the function below
revoke all on public.play_reads from public, anon, authenticated;
insert into public.net_tune (key, val, note) values ('read_seats', 4, 'How many batches of questions one account may have running at the same moment')
on conflict (key) do nothing;

/** The same as play_begin() for a batch of questions. The revision is the one of the last finished action, so that an answer that saw
    the hero before an action can never count as newer than the answer to that action. */
create or replace function public.play_look(p_n integer)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  uid uuid := auth.uid(); r bigint; n_calls bigint; n_reqs bigint; mine int;
  max_n int := coalesce(public.net_tune('batch_max'), 24)::int;
begin
  if uid is null then
    raise exception 'Sign in first' using detail = public.err_ev('e_play_auth', '[]'::jsonb);
  end if;
  if p_n < 1 or p_n > max_n then
    raise exception 'Too many calls in one request' using detail = public.err_ev('e_play_size', jsonb_build_array(max_n));
  end if;
  select s.rev into r from public.play_state s where s.user_id = uid;
  select coalesce(sum(x.calls), 0), coalesce(sum(x.reqs), 0) into n_calls, n_reqs
    from (select calls, reqs from public.play_state where user_id = uid and win > now() - interval '60 seconds'
          union all select calls, reqs from public.play_reads where user_id = uid and win > now() - interval '60 seconds') x;
  if n_calls + p_n > coalesce(public.net_tune('calls_per_min'), 600) or n_reqs + 1 > coalesce(public.net_tune('reqs_per_min'), 240) then
    raise exception 'Too many requests. Wait a moment.' using detail = public.err_ev('e_play_rate', '[]'::jsonb);
  end if;
  for i in 1 .. coalesce(public.net_tune('read_seats'), 4)::int loop
    if pg_try_advisory_xact_lock(hashtextextended('look:' || uid, i)) then mine := i; exit; end if;
  end loop;
  -- Some questions put something in order on the way (a walk that is over, a parcel that goes back). They wait a second for a row
  -- that an action holds; then play() sends them back as not run, and the client asks again.
  perform set_config('lock_timeout', '1s', true);
  if mine is not null then
    begin
      insert into public.play_reads as s (user_id, seat, calls, reqs) values (uid, mine, p_n, 1)
      on conflict (user_id, seat) do update set
        win = case when s.win > now() - interval '60 seconds' then s.win else now() end,
        calls = case when s.win > now() - interval '60 seconds' then s.calls + p_n else p_n end,
        reqs = case when s.win > now() - interval '60 seconds' then s.reqs + 1 else 1 end;
    exception when lock_not_available then mine := null;
    end;
  end if;
  if mine is null then
    raise exception 'Another request of yours is still running. Try again.' using detail = public.err_ev('e_play_busy', '[]'::jsonb);
  end if;
  return jsonb_build_object('rev', coalesce(r, 0), 'ms', coalesce(public.net_tune('batch_ms'), 4000));
end $function$;
revoke all on function public.play_look(integer) from public, anon, authenticated;
grant execute on function public.play_look(integer) to authenticated;    -- play() runs with the player's own rights

select pg_temp.patch('public.play(jsonb)', $a$  st := public.play_begin(case when has_act then key end, p ->> 'i', (p ->> 'n')::bigint, (p ->> 't')::bigint, n, fp);$a$,
$b$  st := case when turn then public.play_begin(case when has_act then key end, p ->> 'i', (p ->> 'n')::bigint, (p ->> 't')::bigint, n, fp)
             else public.play_look(n) end;   /* v0407: questions have seats of their own and wait for nobody */$b$);
select pg_temp.patch('public.play(jsonb)', $a$        item := json_build_object('e', json_build_array(m, nullif(dt, ''), nullif(hnt, ''), code));
        if grp$a$, $b$        item := case when not turn and code in ('55P03', '40P01') then json_build_object('s', 2)   /* v0407 the row it needs is taken: not run */
                     else json_build_object('e', json_build_array(m, nullif(dt, ''), nullif(hnt, ''), code)) end;
        if grp$b$);
-- The heartbeat of the area notes when the hero was last seen; it leaves that for the next time when an action holds the hero.
select pg_temp.patch('public.nearby()', $a$set seen_at = now() where id = c.id; end if;$a$,
$b$set seen_at = now() where id = (select o.id from public.characters o where o.id = c.id for no key update skip locked); end if;   /* v0407 */$b$);
select pg_temp.patch('public.minute_sweep()', $a$  delete from public.contacts where$a$, $b$  delete from public.play_reads where win < now() - interval '1 hour';   /* v0407 */
  delete from public.contacts where$b$);
select pg_temp.patch('public.online_now()', $a$    select c.name from public.play_state s join$a$, $b$    select c.name from (select user_id, win from public.play_state union all select user_id, win from public.play_reads) s join   /* v0407 */$b$);
select pg_temp.patch('public.pulse()', $a$  perform public.night_watch(c.id, true);$a$, $b$  if pg_try_advisory_xact_lock(hashtextextended('hero:' || auth.uid(), 0)) and exists (select 1 from public.characters o where o.id = c.id for no key update skip locked) then
  perform public.night_watch(c.id, true); end if;   /* v0407: not now when an action holds the hero */$b$);

-- ------------------------------------------------------------------------------------------------
-- 4. A post that is gone (SRV-05). When a player settlement with a post is torn down, the parcels that wait there, are on
--    their way there or would go back there move to the nearest city of the world. Hearthmoor is not one of them: whoever
--    sailed from it does not come back.
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.mail_send_v0206(text,text,text,text,bigint[],jsonb,integer)', $a$  if not public.mail_is_post(c.location) then$a$,
$b$  perform 1 from public.settlements where zone in (p_post, c.location) order by id for key share;   /* v0407: a post stays until the parcel is on its way */
  if not public.mail_is_post(c.location) then$b$);
create or replace function public.mail_post_near(p_region text)
 returns text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select z.id from public.zones z join public.regions r on r.id = z.region left join public.regions f on f.id = p_region
   where z.city and z.settlement is null and z.id <> 'hearthmoor'
   order by (r.x - f.x) ^ 2 + (r.y - f.y) ^ 2, z.id limit 1
$function$;
create or replace function public.mail_post_gone(p_post text, p_name text, p_to text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare h uuid;
begin
  if p_post is null or p_to is null then return; end if;
  update public.mail set from_post = p_to where from_post = p_post and collected_at is null;
  for h in with m as (update public.mail set post = p_to where post = p_post and collected_at is null returning to_id) select distinct to_id from m order by 1 loop
    perform public.write_log(h, 'trade', format('The post in %s is closed. What waited there for you now waits in %s.', p_name, (select name from public.zones where id = p_to)));
  end loop;
end $function$;
create or replace function public.settlement_post_on_delete()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if exists (select 1 from public.mail where collected_at is null and old.zone in (post, from_post)) then
    perform public.mail_post_gone(old.zone, old.name, public.mail_post_near(old.region));
  end if;
  return old;
end $function$;
revoke all on function public.mail_post_near(text), public.mail_post_gone(text, text, text), public.settlement_post_on_delete() from public, anon, authenticated;
drop trigger if exists settlement_post_on_delete on public.settlements;
create trigger settlement_post_on_delete after delete on public.settlements for each row when (old.zone is not null) execute function public.settlement_post_on_delete();

-- Parcels whose post went earlier: to the city nearest to the hero they belong to now.
update public.mail m set from_post = coalesce(public.mail_post_near((select z.region from public.characters c join public.zones z on z.id = c.location where c.id = m.from_id)), 'ashcross')
 where m.collected_at is null and m.from_post is not null and not exists (select 1 from public.mail_posts() p where p.id = m.from_post);
update public.mail m set post = coalesce(public.mail_post_near((select z.region from public.characters c join public.zones z on z.id = c.location where c.id = m.to_id)), 'ashcross')
 where m.collected_at is null and m.post is not null and not exists (select 1 from public.mail_posts() p where p.id = m.post);

-- ------------------------------------------------------------------------------------------------
-- 5. The mailbox reads the list of posts once, not once for each letter (SRV-08).
-- ------------------------------------------------------------------------------------------------
drop function if exists public.mail_json(public.mail, uuid);
CREATE OR REPLACE FUNCTION public.mail_json(m mail, me uuid, names jsonb DEFAULT NULL::jsonb)
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
begin
  return (select q.v from (
select json_build_object(
    'id', m.id, 'from', m.from_name, 'from_id', m.from_id,
    'to', (select name from public.characters where id = m.to_id), 'to_id', m.to_id,
    'subject', m.subject, 'body', m.body, 'gold', m.gold,
    'parcel', m.gold > 0 or m.items <> '[]'::jsonb or m.res <> '{}'::jsonb,
    'items', coalesce((select json_agg(public.trade_item_json(jsonb_populate_record(null::public.inventory, e)))
                         from jsonb_array_elements(m.items) e), '[]'::json),
    'res', coalesce((select json_agg(json_build_object('id', x.id, 'name', x.name, 'tier', x.tier, 'qty', x.qty, 'quality', x.quality,
                                         'name_parts', x.name_parts) order by x.s, x.name)
                       from (select r.id, r.name, r.tier, (m.res ->> r.id)::int qty, r.sort s, null::smallint quality, null::jsonb name_parts
                               from public.resources r where m.res ? r.id
                             union all
                             select 'dish:' || d.id, d.name, greatest(1, round(d.tier))::int, (m.res ->> ('dish:' || d.id))::int, 99999, d.quality, d.name_parts
                               from public.dishes d where m.res ? ('dish:' || d.id)) x), '[]'::json),  /* v0321 dishes */
    'post', m.post, 'post_name', case when names is null then (select p.name from public.mail_posts() p where p.id = m.post limit 1) else names ->> m.post end,
    'from_post', m.from_post,
    'sent_at', m.sent_at, 'arrives_at', m.arrives_at, 'arrived', m.arrives_at <= now(),
    'read', m.read_at is not null, 'collected', m.collected_at is not null, 'returned', m.returned,
    'expires_at', case when m.post is not null and m.collected_at is null and not m.returned
                       then m.arrives_at + make_interval(days => public.mail_keep_days()) end,
    'mine', m.to_id = me)
  ) q(v) limit 1);
end
$function$;
revoke all on function public.mail_json(public.mail, uuid, jsonb) from public, anon, authenticated;
create or replace function public.mail_state()
 returns json
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare c public.characters := public.my_character(); posts jsonb; names jsonb;
begin
  if c.id is null then return null; end if;
  perform public.mail_settle(c.id);
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'region', p.region, 'region_name', p.region_name) order by p.region_name, p.name), '[]'),
         coalesce(jsonb_object_agg(p.id, p.name), '{}') into posts, names from public.mail_posts() p;
  return json_build_object(
    'here', case when names ? c.location then json_build_object('id', c.location, 'name', names ->> c.location) end,
    'posts', posts,
    'inbox', coalesce((select json_agg(public.mail_json(m, c.id, names) order by m.arrives_at desc)
                         from (select * from public.mail where to_id = c.id and not hidden_to and arrives_at <= now()
                                order by arrives_at desc limit 100) m), '[]'::json),
    'sent', coalesce((select json_agg(public.mail_json(m, c.id, names) order by m.sent_at desc)
                        from (select * from public.mail where from_id = c.id and not hidden_from
                                and (arrives_at > now() or (collected_at is null and post is not null and not returned))
                               order by sent_at desc limit 50) m), '[]'::json),
    'sent_today', (select count(*) from public.mail where from_id = c.id and sent_at > now() - interval '1 day' and not returned),
    'daily_max', public.mail_daily_max(), 'max_stacks', public.mail_max_stacks(),
    'letter_fee', public.mail_letter_fee(), 'stack_fee', 2, 'parcel_base_fee', 10, 'keep_days', public.mail_keep_days(), 'free_postage', public.side_fx(c.id, 'free_postage') > 0);
end $function$;

-- ------------------------------------------------------------------------------------------------
-- 6. The duel ladder finds the duellists once, then sorts them (SRV-07).
-- ------------------------------------------------------------------------------------------------
create or replace function public.pvp_ladder()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare me public.characters := public.my_character(); top jsonb;
begin
  with duellists as materialized (
    select distinct u.id from public.pvp_fights p, unnest(p.side_a || p.side_b) u(id) where p.live and p.status = 'done' and p.kind = '1v1')
  select jsonb_agg(to_jsonb(t) order by t.rating desc, t.wins desc) into top from (
    select c.name, c.level, c.class, c.pvp_rating as rating, c.pvp_wins as wins, c.pvp_losses as losses
      from public.characters c join duellists d on d.id = c.id
     order by c.pvp_rating desc, c.pvp_wins desc limit 20) t;
  return jsonb_build_object('top', coalesce(top, '[]'::jsonb), 'me', jsonb_build_object('rating', me.pvp_rating, 'wins', me.pvp_wins, 'losses', me.pvp_losses));
end $function$;

-- ------------------------------------------------------------------------------------------------
-- 7. Helpers that work with any hero are for the server alone (SRV-09); helpers nothing calls any more are gone (SRV-10).
-- ------------------------------------------------------------------------------------------------
revoke all on function public.hero_camp_gear(public.characters), public.hero_pitch(public.characters), public.alchemy_extra_chance(uuid),
  public.gloom_hp(public.characters, integer, integer, timestamptz) from public, anon, authenticated;

drop function if exists public.admin_find(text);
drop function if exists public.auto_salvage_bag();
drop function if exists public.auto_salvage_preview(jsonb);
drop function if exists public.auto_salvage_rule(uuid, public.inventory, jsonb);
drop function if exists public.battle_belt_on_update();
drop function if exists public.battle_potion_on_update();
drop function if exists public.finish_hunt();
drop function if exists public.junk_buy(integer);
drop function if exists public.my_tool_work(text);
drop function if exists public.pvp_fighter(uuid, text);
drop function if exists public.pvp_get(bigint);
drop function if exists public.pvp_max_rounds();
drop function if exists public.rarity_down(text);
drop function if exists public.req_factors(text, text, text);
drop function if exists public.shop_price(public.item_templates);
drop function if exists public.siege_field_rounds();
drop function if exists public.skill_cost(integer);
drop function if exists public.station_npc(text);
drop function if exists public.tool_prof(text);
drop function if exists public.tree_class(public.characters);

-- ------------------------------------------------------------------------------------------------
-- 8. What a piece is worth to the one who wears it (CRF-01). Every line it has counts: also uses and load of a belt, room for
--    materials, speed, Spikes and every share (health, crit, resistances...). It decides only which drops Auto-Dismantle keeps;
--    no price is made of it. src/lib/itemnums.ts has the same three functions (tests/db/true_worth.test.mjs compares them).
-- ------------------------------------------------------------------------------------------------
create or replace function public.item_lines(i public.inventory, t public.item_templates)
 returns jsonb
 language plpgsql
 immutable
 set search_path to 'public'
as $function$
declare q numeric := coalesce(i.quality_mult, 1); up int := coalesce(i.upgrade, 0);
begin
  return (select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from (
    select x.k, sum(x.v) as v from (
      select b.k, round(b.v * q) as v from (values ('atk', t.atk), ('def', t.def), ('str', t.str), ('dex', t.dex), ('agi', t.agi), ('intellect', t.intellect),
        ('spirit', t.spirit), ('vit', t.vit), ('resolve', t.resolve), ('capacity', t.capacity), ('res_capacity', t.res_capacity)) b(k, v)
      union all values ('speed', t.speed), ('spell_power', t.spell_power), ('spikes', t.spikes * q), ('mount_speed', t.mount_speed),
        -- a belt: as belt_stats() works it out
        ('belt_uses', case when t.slot = 'belt' then (t.belt_uses + up / 2 + case when public.rarity_rank(coalesce(i.rarity, t.rarity)) >= public.rarity_rank('epic') then 1 else 0 end)::numeric end),
        ('belt_carry', case when t.slot = 'belt' then round(t.belt_carry * q) + 4 * up end)
      union all select e.key, e.value::numeric * q from jsonb_each_text(coalesce(t.mods, '{}'::jsonb)) e
      union all select e.key, e.value::numeric from jsonb_each_text(case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end) e) x(k, v)
     group by x.k having sum(x.v) <> 0) s);
end $function$;

/** What one unit of a line is worth, in points of attack or armor. A share is measured by the best that an enchantment gives (ench_max),
    and that best is worth as much as the best line of an attribute at the same level. Less damage taken is a negative line. */
create or replace function public.line_worth(k text, lvl integer)
 returns numeric
 language plpgsql
 immutable
 set search_path to 'public'
as $function$
declare m numeric := 2 + greatest(1, lvl) / 2.0;
begin
  return case
    when k in ('atk', 'def') then 1
    when k in ('str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve') then 2
    when k = 'mana' then 0.6 when k = 'spell_power' then 200
    when k = 'capacity' then 5 when k = 'res_capacity' then 0.01
    when k = 'belt_uses' then 10 when k = 'belt_carry' then 0.2 when k = 'mount_speed' then 100
    when k like 'res\_%' then m / (0.03 + 0.0015 * greatest(1, lvl))
    when k like '%:taken' then m / -0.04
    else m / case
      when k in ('regen') then 0.004 when k = 'mregen' then 0.006 when k = 'combo:mana' then 0.008 when k = 'living' then 0.01
      when k in ('kill:heal', 'broke:heal') then 0.012 when k = 'start:shield' then 0.015 when k = 'dodge' then 0.02
      when k in ('crit', 'lifesteal', 'acc', 'pen', 'spen', 'block', 'thorns', 'xp_pct', 'loot_pct', 'summon_leech', 'state:dmg') then 0.03
      when k in ('double', 'tenacity', 'gold_pct', 'pet') then 0.04
      when k in ('spikes', 'heal_pow', 'summon_taunt', 'combo:dmg', 'lo:dmg') then 0.06 when k = 'ally_hp' then 0.07
      when k in ('crit_dmg', 'summon_dmg', 'broke:dmg', 'ans:pow') then 0.08
      when k in ('speed', 'first_strike', 'summon_hp') then 0.10 when k = 'summon_def' then 0.15
      else 0.05 end
    end;
end $function$;

/** Does piece `a` leave no doubt against piece `b`? Either no line of b is higher, or a is worth clearly more (a tenth). */
create or replace function public.lines_beat(a jsonb, b jsonb, lvl integer)
 returns boolean
 language plpgsql
 immutable
 set search_path to 'public'
as $function$
declare k text; d numeric; w numeric; wa numeric := 0; wb numeric := 0; higher boolean := false;
begin
  for k in select jsonb_object_keys(a || b) loop
    w := public.line_worth(k, lvl);
    wa := wa + coalesce((a ->> k)::numeric, 0) * w; wb := wb + coalesce((b ->> k)::numeric, 0) * w;
    d := (coalesce((b ->> k)::numeric, 0) - coalesce((a ->> k)::numeric, 0)) * sign(w);
    if d > 0.000001 then higher := true; end if;
  end loop;
  return not higher or wb < wa - 0.1 * abs(wa);
end $function$;
revoke all on function public.item_lines(public.inventory, public.item_templates), public.line_worth(text, integer), public.lines_beat(jsonb, jsonb, integer) from public, anon, authenticated;

-- "Possible upgrades": a piece stays unless what is worn, or a better copy in the bag, beats it without a doubt.
create or replace function pg_temp.new_better() returns void language plpgsql as $$
declare src text := pg_get_functiondef('public.auto_salvage_check(uuid, public.inventory, jsonb)'::regprocedure); i int; j int;
begin
  if position('v0407' in src) > 0 then return; end if;
  i := position('    pw := public.item_power(i, t);' in src); j := position(E'  -- rules\n' in src);
  if i = 0 or j < i or position('worn numeric; ok boolean; pw numeric; spare int;' in src) = 0 then raise exception 'auto_salvage_check has changed'; end if;
  execute replace(left(src, i - 1), 'worn numeric; ok boolean; pw numeric; spare int;', 'worn jsonb; mine jsonb; empty boolean; ok boolean; spare int;') || $b$    -- v0407: every line counts, and in doubt the piece stays
    mine := public.item_lines(i, t);
    select coalesce(jsonb_agg(public.item_lines(w, wt)), '[]') into worn
      from public.inventory w join public.item_templates wt on wt.id = w.item_id
     where w.character_id = cid and w.equip_slot = any (public.equip_slots_for(t.slot))
       and (wt.slot = t.slot or t.slot in ('weapon', 'shield') and not exists (   -- a sword next to a shield is measured with the weapon
              select 1 from public.inventory s join public.item_templates st on st.id = s.item_id
               where s.character_id = cid and s.equip_slot = any (public.equip_slots_for(t.slot)) and st.slot = t.slot));
    empty := worn = '[]' or (t.slot not in ('weapon', 'shield') and jsonb_array_length(worn) < cardinality(public.equip_slots_for(t.slot)));
    if empty or exists (select 1 from jsonb_array_elements(worn) w where not public.lines_beat(w, mine, c.level)) then
      -- How many copies in the bag beat this one (or are its equal and came first), and could be worn instead.
      select count(*) into spare from (
        select 1 from public.inventory o join public.item_templates ot on ot.id = o.item_id, lateral (select public.item_lines(o, ot)) x(l)
         where o.character_id = cid and o.id <> i.id and not o.equipped and o.equip_slot is null and ot.slot = t.slot
           and (t.slot <> 'weapon' or ot.wtype is not distinct from t.wtype)
           and public.lines_beat(x.l, mine, c.level) and (o.id < i.id or not public.lines_beat(mine, x.l, c.level))
           and (empty or exists (select 1 from jsonb_array_elements(worn) w where not public.lines_beat(w, x.l, c.level)))
           and public.gear_req_error(cid, ot) is null
         limit 2) s;
      if spare < (case when t.slot = 'ring' then 2 else 1 end) then return jsonb_build_object('keep', case when empty then 'empty slot' else 'better' end); end if;
    end if;
  end if;
$b$ || substr(src, j);
end $$;
select pg_temp.new_better();
drop function if exists public.item_power(public.inventory, public.item_templates);

-- ------------------------------------------------------------------------------------------------
-- 9. The work of a bench (CRF-02, CRF-05). The gold a tool saves is a share of the gold that was paid, never the whole of
--    it. The result names the pieces that were made (at most twenty), so that the bench can show them.
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.craft_untaxed(text, integer)', 'exc int := 0; saved int := 0; units int := 0;', 'exc int := 0; saved int := 0; made bigint[] := ''{}'' /* v0407 */; units int := 0;');
select pg_temp.patch('public.craft_untaxed(text, integer)', E'        junk := junk + 1;\n', E'        junk := junk + 1;\n        if cardinality(made) < 20 then made := made || inv_id; end if;  /* v0407 */\n');
select pg_temp.patch('public.craft_untaxed(text, integer)', E'/* hearts */\n      units := units + 1;\n', E'/* hearts */\n      if r.kind <> ''ammo'' and cardinality(made) < 20 then made := made || inv_id; end if;  /* v0407 */\n      units := units + 1;\n');
select pg_temp.patch('public.craft_untaxed(text, integer)', '''heart'', hrt /* hearts */)', '''heart'', hrt /* hearts */, ''made'', to_jsonb(made), ''paid'', gold1 * n /* v0407 */)');
select pg_temp.patch('public.craft_now(text, integer)', 'floor(r.gold::bigint * n * 0.04 * public.tier_pow(tier) * pw);',
  'floor(coalesce((select (x.craft_last ->> ''paid'')::numeric from public.characters x where x.id = c.id), 0) * public.soft_up(0.04 * public.tier_pow(tier) * pw, 0.6));  /* v0407 */');

-- ------------------------------------------------------------------------------------------------
-- 10. The workshop and the bank do what the screen showed (CRF-07): the hand that reforges says which piece it saw, and the
--     one that buys a vault says which vault. Asked twice at once, the second answer is that things have changed.
-- ------------------------------------------------------------------------------------------------
do $do$
declare src text;
begin
  if to_regprocedure('public.reforge_item(bigint, text, boolean)') is not null then
    src := pg_get_functiondef('public.reforge_item(bigint, text, boolean)'::regprocedure);
    if position('p_keep boolean DEFAULT true)' in src) = 0 or position('  select * into t from public.item_templates where id = i.item_id;' in src) = 0 then raise exception 'reforge_item has changed'; end if;
    drop function public.reforge_item(bigint, text, boolean);
    src := replace(src, 'p_keep boolean DEFAULT true)', 'p_keep boolean DEFAULT true, p_from text DEFAULT null)');
    execute replace(src, '  select * into t from public.item_templates where id = i.item_id;', $x$  if p_from is distinct from i.item_id and p_from is not null then  /* v0407 */
    raise exception 'An item in your bag has changed. Look at it again.' using detail = public.err_ev('e_bag_changed', '[]'::jsonb);
  end if;
  select * into t from public.item_templates where id = i.item_id;$x$);
  end if;
  if to_regprocedure('public.bank_vault_buy()') is not null then
    src := pg_get_functiondef('public.bank_vault_buy()'::regprocedure);
    if position('bank_vault_buy()' in src) = 0 or position('  perform public.bank_pay(c, v.gold);' in src) = 0 then raise exception 'bank_vault_buy has changed'; end if;
    drop function public.bank_vault_buy();
    src := replace(src, 'bank_vault_buy()', 'bank_vault_buy(p_grade int DEFAULT null)');
    execute replace(src, '  perform public.bank_pay(c, v.gold);', $x$  if p_grade <> v.grade then  /* v0407 */
    raise exception 'Your vault has changed. Look at it again.' using detail = public.err_ev('e_vault_changed', '[]'::jsonb);
  end if;
  perform public.bank_pay(c, v.gold);$x$);
  end if;
end $do$;
revoke all on function public.reforge_item(bigint, text, boolean, text), public.bank_vault_buy(int) from public, anon;
grant execute on function public.reforge_item(bigint, text, boolean, text), public.bank_vault_buy(int) to authenticated;

-- ------------------------------------------------------------------------------------------------
-- 11. What is made of wood comes apart into wood (CRF-08): decks, quills, fishing rods and the enchanter's rod too.
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.dismantle_yield(public.inventory, public.item_templates)', '''totem'', ''lute'', ''crossbow'') then mat := ''plank'';', '''totem'', ''lute'', ''crossbow'', ''deck'', ''quill'') then mat := ''plank'';');
select pg_temp.patch('public.dismantle_yield(public.inventory, public.item_templates)', '  elsif t.slot in (''shield'', ''tool'') then mat := ''ingot'';', '  elsif t.tool_kind in (''fishrod'', ''rod'') then mat := ''plank'';  /* v0407 */' || E'\n' || '  elsif t.slot in (''shield'', ''tool'') then mat := ''ingot'';');

-- ------------------------------------------------------------------------------------------------
-- Ukrainian texts.
-- ------------------------------------------------------------------------------------------------
with t(section, k, uk, src) as (values
  ('code', 'e_need_gold_for_that_stake', 'Для такої ставки вам потрібно {0} золота', 'You need {0} gold for that stake'),
  ('code', 'e_challenger_no_longer_has', 'Той, хто викликає, вже не має {0} золота на ставку', 'The challenger no longer has {0} gold for the stake'),
  ('code', 'e_vault_changed', 'Ваше сховище змінилося. Погляньте на нього ще раз.', 'Your vault has changed. Look at it again.'),
  ('ui', '{0} challenges you to a fight! {1} and you stake {2} gold each, the others fight for honour. Answer under "Heroes here" within 3 minutes.', '{0} викликає вас на бій! {1} і ви ставите по {2} золота, решта б’ється заради честі. Відповідайте в розділі «Герої поруч» протягом 3 хвилин.', null),
  ('ui', '{0} challenges your party to a fight! {1} and you stake {2} gold each, the others fight for honour. Answer under "Heroes here" within 3 minutes.', '{0} викликає ваш загін на бій! {1} і ви ставите по {2} золота, решта б’ється заради честі. Відповідайте в розділі «Герої поруч» протягом 3 хвилин.', null),
  ('ui', '{0} and {1} stake {2} gold each. The others fight for honour.', '{0} і {1} ставлять по {2} золота. Решта б’ється заради честі.', null),
  ('ui', 'The pot of {0} gold goes to {1}.', 'Увесь банк, {0} золота, забирає {1}.', null),
  ('ui', '{0} and you stake {1} gold each, the others fight for honour.', '{0} і ви ставите по {1} золота, решта б’ється заради честі.', null),
  ('ui', 'You and {0} stake', 'Ви і {0} ставите по', null),
  ('ui', 'each, the others fight for honour.', 'кожен, решта б’ється заради честі.', null),
  ('ui', 'You fought for honour: your own gold was not at stake.', 'Ви билися заради честі: вашого золота у ставці не було.', null),
  ('ui', '{0} gold each from {1}', 'по {0} золота ставлять {1}', null),
  ('ui', 'Your side is you{0}; theirs is {1}{2}. The fight is played live, turn by turn, 30 seconds a turn, with your skills and belt. Nobody is hurt for real: you leave with the health and mana you came with. A stake is between you and {3}: you two put it up, and the one whose side wins takes it all. Party members fight for honour and pay nothing.',
   'На вашому боці ви{0}; на іншому {1}{2}. Бій іде наживо, хід за ходом, 30 секунд на хід, з вашими вміннями й поясом. По-справжньому ніхто не постраждає: ви вийдете з тим здоров’ям і маною, з якими прийшли. Ставка лише між вами і {3}: її вносите ви двоє, і той, чия сторона перемогла, забирає все. Члени загону б’ються заради честі й нічого не платять.', null),
  ('ui', 'You can put up a <strong>stake</strong>: you and the hero who accepts put it up, and the one of you whose side wins takes it all. Party members fight for honour: they pay nothing and win nothing. A draw gives it back.',
   'Можна зробити <strong>ставку</strong>: її вносите ви й герой, який приймає виклик, і той із вас, чия сторона перемогла, забирає все. Члени загону б’ються заради честі: нічого не платять і нічого не виграють. За нічиєї ставка повертається.', null),
  ('ui', 'The <strong>stake</strong> is taken from the challenger and from the one who accepts when the fight starts; whoever of the two is on the winning side takes the pot. The gold of party members is never touched. A draw returns the stake.',
   '<strong>Ставку</strong> на початку бою беруть у того, хто викликає, і в того, хто приймає виклик; хто з двох опинився на боці переможців, той забирає весь банк. Золота членів загону ніхто не чіпає. За нічиєї ставка повертається.', null),
  ('ui', 'The post in {0} is closed. What waited there for you now waits in {1}.', 'Пошту в місці {0} закрито. Те, що чекало там на вас, тепер чекає тут: {1}.', null),
  ('ui', '{0} attack vs {1}', '{0} атаки проти: {1}', null),
  ('ui', '{0} armor vs {1}', '{0} броні проти: {1}', null),
  ('ui', '{0} spell power vs {1}', '{0} сили чар проти: {1}', null),
  ('ui', '{0} uses per fight vs {1}', '{0} використань за бій проти: {1}', null),
  ('ui', '{0} carried of each vs {1}', '{0} місць для кожних ліків проти: {1}', null),
  ('ui', '{0} bag slots vs {1}', '{0} місць у сумці проти: {1}', null),
  ('ui', '{0} (main hand)', '{0} (основна рука)', null),
  ('ui', '{0} (off hand)', '{0} (друга рука)', null),
  ('ui', 'Uses per fight', 'Використань за бій', null),
  ('ui', 'Carries of each', 'Вміщує кожних ліків', null),
  ('ui', 'Travel speed', 'Швидкість подорожі', null),
  ('ui', 'gear you can wear now that is better than what you wear, or may be: when in doubt it stays (also what fills an empty slot); weapons only of the kind you fight with; only the best copy',
   'спорядження, яке ви вже можете вдягнути і яке краще за вдягнене або може бути кращим: якщо є сумнів, річ лишається (також те, що займе порожнє місце); зброя лише того виду, яким ви б’єтеся; лише найкращий екземпляр', null),
  ('ui', 'may be better than worn', 'може бути краще за вдягнене', null),
  ('ui', 'Sell at the auction', 'Продаж на аукціоні', null),
  ('ui', '{0} more are in your bag.', 'Ще {0} шт. лежить у вашій сумці.', null),
  ('ui', '{0} is on the way. The game begins when the whole world is here: {1} of {2} parts.', '{0} уже в дорозі. Гра почнеться, щойно завантажиться весь світ: {1} із {2} частин.', null),
  ('ui', 'The world is still coming in: {0} of {1} parts. You can choose a name meanwhile.', 'Світ іще завантажується: {0} із {1} частин. А ви тим часом можете вибрати ім’я.', null)
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, t.section, t.k, t.uk, coalesce(t.src, t.k), 'v0.40.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
