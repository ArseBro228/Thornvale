-- 0348: a group that fights while everybody is away gets there, however slow the server is.
--   Whoever stops a Group Auto-Battle or leaves it has the fights up to that moment first. For `group_rest_secs` seconds they are looked at as always, after that the rest
--   is worked out from what is known. Where nothing is known (the weather is about to turn, a meal ends, the bandages run out) one real fight shows it, and then it goes on.
--   Nobody waits longer than `group_wait_secs` for it. What is open then stays in the books of the run (`party_autos.asks`: who has asked to go, and when): the next request of
--   anybody in the group, or the job of the minute, goes on from there up to that moment, and then he goes. Fights are booked one block at a time (`next_at` = up to here), so
--   nothing is counted twice and nothing is left out.
-- While there is time for everything the fights and their pay are those of 0324, with the same dice.
-- One transaction, may be run again. Groups that are fighting now need nothing.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

alter table public.party_autos add column if not exists asks jsonb not null default '[]';
comment on column public.party_autos.asks is 'who has asked to go, and when, while fights up to that moment were still open: [{"who": hero, "at": time}], the first of them first';
insert into public.combat_tune (key, val, note) values
  ('group_rest_secs', 3, 'Group Auto-Battle: seconds of real fights for whoever stops or leaves; after that the rest is worked out'),
  ('group_wait_secs', 6, 'Group Auto-Battle: whoever stops or leaves waits no longer than this; what is open then follows with the next requests'),
  ('group_lag_mins', 30, 'Group Auto-Battle: a group whose heroes are all away and that is still further behind after a look has the rest worked out')
on conflict (key) do nothing;

-- ------------------------------------------------------------------------------------------------
-- 1. Going
-- ------------------------------------------------------------------------------------------------
-- Hours of a group that nobody has seen and that are not in the books yet? (Two or three minutes are its own rhythm.)
create or replace function public.party_auto_behind(r public.party_autos) returns boolean
 language plpgsql stable security definer set search_path to 'public' as $$
begin
  return r.next_at < now() - interval '1 minute' and (r.next_at < now() - interval '3 minutes' or public.party_auto_seen(r) <= now() - public.nearby_window());
end $$;

-- One hero goes: with the leader the run is over for everybody, without anybody else the others go on.
create or replace function public.party_auto_parted(rid bigint, who uuid) returns void
 language plpgsql security definer set search_path to 'public' as $$
begin
  if exists (select 1 from public.party_autos where id = rid and leader_id = who) then
    perform public.party_auto_end(rid, 'stopped');
    return;
  end if;
  perform public.party_auto_release(who, rid, 'left');
  if (select count(*) from public.characters where group_auto = rid) < 2 then perform public.party_auto_end(rid, 'alone'); end if;
  -- The fights with him say nothing about the group without him.
  update public.party_autos set known = false, asks = coalesce((select jsonb_agg(x.e order by x.o) from jsonb_array_elements(asks) with ordinality x(e, o) where x.e ->> 'who' <> who::text), '[]')
   where id = rid and status = 'active';
end $$;

-- One hero wants to go, now. The fights up to now come first. true = he is gone; false = some of them are still open: he goes when they are in the books,
-- with the next request of the group. If a call books nothing at all, he goes without them: nobody is ever kept.
create or replace function public.party_auto_part(rid bigint, who uuid) returns boolean
 language plpgsql security definer set search_path to 'public' as $$
declare r public.party_autos; was timestamptz; more boolean;
begin
  select a.next_at, exists (select 1 from jsonb_array_elements(a.asks) x where (x ->> 'at')::timestamptz >= now()) into was, more from public.party_autos a where a.id = rid;
  if not more then perform public.party_auto_settle(rid); end if;   -- when a whole party parts, once for all of them
  select * into r from public.party_autos where id = rid for update;
  if r.status <> 'active' or not exists (select 1 from public.characters where id = who and group_auto = rid) then return true; end if;   -- its end came on the way
  if more or (r.next_at > was and public.party_auto_behind(r)) then
    update public.party_autos set look_at = null,
           asks = asks || case when exists (select 1 from jsonb_array_elements(asks) x where x ->> 'who' = who::text) then '[]'::jsonb else jsonb_build_array(jsonb_build_object('who', who, 'at', now())) end
     where id = rid;
    return false;
  end if;
  perform public.party_auto_parted(rid, who);
  return true;
end $$;
revoke all on function public.party_auto_behind(public.party_autos), public.party_auto_parted(bigint, uuid), public.party_auto_part(bigint, uuid) from public, anon, authenticated;

create or replace function public.party_auto_stop() returns json
 language plpgsql security definer set search_path to 'public' as $$
declare c public.characters; r public.party_autos;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.group_auto is null then raise exception 'You are not on Group Auto-Battle' using detail = public.err_ev('e_are_not_on_group', '[]'::jsonb); end if;
  perform public.party_auto_part(c.group_auto, c.id);   /* v0324, v0348 */
  select * into r from public.party_autos where id = c.group_auto;
  if r.status = 'active' and not exists (select 1 from public.characters where id = c.id and group_auto = r.id) then
    perform public.party_note(r.party_id, format('%s leaves the Group Auto-Battle.', c.name));
  end if;
  return public.party_auto_json(r.party_id, c.id);
end $$;

create or replace function public.party_auto_on_leave() returns trigger
 language plpgsql security definer set search_path to 'public' as $$
declare rid bigint;
begin
  select group_auto into rid from public.characters where id = old.character_id;
  if rid is not null then perform public.party_auto_part(rid, old.character_id); end if;   /* v0324, v0348 */
  return old;
end $$;

select pg_temp.patch('public.party_auto_settle(bigint)', $a$  if r.status = 'active' and r.next_at < now() - interval '1 minute'
     and (r.next_at < now() - interval '3 minutes' or public.party_auto_seen(r) <= now() - public.nearby_window()) then$a$, $b$  if r.status = 'active' and public.party_auto_behind(r) then$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. The loop
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.party_auto_run(bigint, boolean, boolean)', $a$mana jsonb; pid bigint; rest boolean;$a$, $b$mana jsonb; pid bigint; rest boolean; ask jsonb;$b$);
select pg_temp.patch('public.party_auto_run(bigint, boolean, boolean)', $a$when p_wait then 3 else 2.5 end;$a$, $b$when p_wait then public.ct('group_rest_secs') else 2.5 end;$b$);
select pg_temp.patch('public.party_auto_run(bigint, boolean, boolean)', $a$    exit when r.status <> 'active' or r.next_at > now() or i > 300;$a$,
$b$    ask := r.asks -> 0;   /* v0348: somebody goes at that moment, and not before the fights up to it are in the books */
    exit when r.status <> 'active' or (r.next_at > now() and ask is null) or i > 300;$b$);
select pg_temp.patch('public.party_auto_run(bigint, boolean, boolean)', $a$    stop_at := seen + public.offline_cap();
    if r.next_at >= stop_at then   -- nobody came back for too long: that moment is when it ends
      perform public.play_at(ids, stop_at);
      perform public.party_auto_end(rid, 'offline'); exit;
    end if;$a$,
$b$    stop_at := least(seen + public.offline_cap(), (ask ->> 'at')::timestamptz);
    if r.next_at >= stop_at then   -- nobody came back for too long: that moment is when it ends
      perform public.play_at(ids, stop_at);
      if ask is null or stop_at < (ask ->> 'at')::timestamptz then perform public.party_auto_end(rid, 'offline'); exit; end if;
      update public.party_autos set asks = asks - 0 where id = rid;
      perform public.party_auto_parted(rid, (ask ->> 'who')::uuid);
      select array_agg(c.id order by c.id) into ids from public.characters c where c.group_auto = rid;
      free := false;
      continue;
    end if;
    exit when p_wait and i > 1 and clock_timestamp() - t0 > make_interval(secs => public.ct('group_wait_secs'));   /* v0348: what is open now stays open */$b$);
-- When the time for looking is over the rest is worked out for whoever waits, and for a group that nobody has seen when it is far behind all the same: gear that breaks piece by
-- piece asks for real fights over and over. (At least one block after each real fight, more of them only up to 3.6 seconds: 240 times that is the longest rest between two looks.)
-- After a block in which somebody fell or rose a real fight comes first: one bad fight must not stand for all that follow.
select pg_temp.patch('public.party_auto_run(bigint, boolean, boolean)', $a$    rest := p_wait and clock_timestamp() - t0 > make_interval(secs => most);$a$,
$b$    rest := way is distinct from 'go' and (ask is not null or clock_timestamp() - t0 > make_interval(secs => most) and (p_wait
              or p_job and quiet and r.next_at < now() - make_interval(mins => public.ct('group_lag_mins')::int) and (again = 0 or clock_timestamp() - t0 < interval '3.6 seconds')));$b$);
select pg_temp.patch('public.party_auto_run(bigint, boolean, boolean)', $a$free := way = 'ok' or (way = 'go' and again < 12);$a$, $b$free := way = 'ok' or (way = 'go' and again < 12 and not rest);$b$);
select pg_temp.patch('public.party_auto_run(bigint, boolean, boolean)', $a$    exit when big or (i > 1 and clock_timestamp() - t0 > make_interval(secs => most));$a$,
$b$    -- What is not known a real fight shows; whoever waits for it has his limit above.
    exit when big or (i > 1 and not p_wait and clock_timestamp() - t0 > make_interval(secs => most));$b$);
select pg_temp.patch('public.party_auto_run(bigint, boolean, boolean)', $a$look_at = case when not (p_job and quiet) then a.look_at$a$,
$b$look_at = case when a.asks <> '[]' then null when not (p_job and quiet) then a.look_at$b$);

-- The fights of a run whose party has parted in the meantime belong to no party.
select pg_temp.patch('public.party_auto_fight(public.party_autos, timestamptz)', $a$  values (r.party_id, m.id, m.name,$a$, $b$  values ((select p.id from public.parties p where p.id = r.party_id), m.id, m.name,$b$);
select pg_temp.patch('public.party_auto_ff(public.party_autos, timestamptz, timestamptz, boolean)', $a$    select r.party_id, x.id, x.name, x.level, x.kind,$a$, $b$    select (select p.id from public.parties p where p.id = r.party_id), x.id, x.name, x.level, x.kind,$b$);
