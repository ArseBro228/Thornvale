-- v0.19.8: mail (world overhaul, stage 3).
--
-- Every city and every guild village or city has a post. From a post you can send:
--   * a letter to any hero by name: 5 gold, arrives in 1 minute, can be read anywhere;
--   * a parcel: up to 6 stacks (each item is a stack, each material is a stack) plus gold,
--     10 gold + 2 gold per stack, takes 5 to 30 minutes by distance, and waits at the post the
--     sender picks. The receiver collects it there in person.
-- An uncollected parcel goes back to the sender after 14 days (to the post it was sent from).
-- The receiver can also send a parcel back at once, for free. At most 30 sends a day.
-- Blocked heroes can't mail each other. You may mail yourself (to move things between cities).
-- No cron: returns are handled when either side opens the mail. Re-runnable.

create table if not exists public.mail (
  id           bigint generated always as identity primary key,
  from_id      uuid references public.characters(id) on delete set null,
  from_name    text not null,
  to_id        uuid not null references public.characters(id) on delete cascade,
  subject      text not null default '',
  body         text not null default '',
  gold         int not null default 0 check (gold >= 0),
  items        jsonb not null default '[]',   -- inventory rows as they were when sent
  res          jsonb not null default '{}',   -- {resource_id: qty}
  post         text,                          -- where a parcel waits (zone id); null for letters
  from_post    text,
  sent_at      timestamptz not null default now(),
  arrives_at   timestamptz not null,
  read_at      timestamptz,
  collected_at timestamptz,
  returned     boolean not null default false,
  hidden_to    boolean not null default false,
  hidden_from  boolean not null default false
);
create index if not exists mail_to on public.mail (to_id, arrives_at desc);
create index if not exists mail_from on public.mail (from_id, sent_at desc);
alter table public.mail enable row level security;

create or replace function public.mail_letter_fee() returns int language sql immutable as $$ select 5 $$;
create or replace function public.mail_parcel_fee(stacks int) returns int language sql immutable as $$ select 10 + 2 * greatest(stacks, 0) $$;
create or replace function public.mail_max_stacks() returns int language sql immutable as $$ select 6 $$;
create or replace function public.mail_daily_max() returns int language sql immutable as $$ select 30 $$;
create or replace function public.mail_keep_days() returns int language sql immutable as $$ select 14 $$;

-- All posts: cities, and guild villages and cities.
create or replace function public.mail_posts() returns table (id text, name text, region text, region_name text, x numeric, y numeric)
language sql stable security definer set search_path = public as $$
  select z.id, z.name, z.region, r.name, r.x, r.y
    from public.zones z join public.regions r on r.id = z.region
   where z.city
  union all
  select s.zone, s.name, s.region, r.name, r.x, r.y
    from public.settlements s join public.regions r on r.id = s.region
   where s.type in ('village', 'city') and s.zone is not null
$$;

create or replace function public.mail_is_post(p_zone text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.mail_posts() p where p.id = p_zone)
$$;

-- Parcel travel time between two posts: 5 minutes plus 1 per map step, at most 30.
create or replace function public.mail_parcel_secs(p_from text, p_to text) returns int
language sql stable security definer set search_path = public as $$
  select case when p_from = p_to then 300 else
    least(1800, 300 + coalesce((
      select round(60 * sqrt(power(a.x - b.x, 2) + power(a.y - b.y, 2)))::int
        from public.mail_posts() a, public.mail_posts() b where a.id = p_from and b.id = p_to limit 1), 1500)) end
$$;

-- Send parcels that waited too long back to the sender.
create or replace function public.mail_settle(cid uuid) returns void
language sql security definer set search_path = public as $$
  update public.mail m
     set to_id = m.from_id, from_id = m.to_id,
         from_name = (select name from public.characters where id = m.to_id),
         post = m.from_post, from_post = m.post, returned = true, read_at = null,
         sent_at = now(), arrives_at = now() + make_interval(secs => public.mail_parcel_secs(m.post, m.from_post)),
         hidden_to = false, hidden_from = false
   where (m.to_id = cid or m.from_id = cid)
     and m.collected_at is null and not m.returned and m.from_id is not null
     and (m.gold > 0 or m.items <> '[]'::jsonb or m.res <> '{}'::jsonb)
     and m.arrives_at < now() - make_interval(days => public.mail_keep_days())
$$;

create or replace function public.mail_json(m public.mail, me uuid) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'id', m.id, 'from', m.from_name, 'from_id', m.from_id,
    'to', (select name from public.characters where id = m.to_id), 'to_id', m.to_id,
    'subject', m.subject, 'body', m.body, 'gold', m.gold,
    'parcel', m.gold > 0 or m.items <> '[]'::jsonb or m.res <> '{}'::jsonb,
    'items', coalesce((select json_agg(public.trade_item_json(jsonb_populate_record(null::public.inventory, e)))
                         from jsonb_array_elements(m.items) e), '[]'::json),
    'res', coalesce((select json_agg(json_build_object('id', r.id, 'name', r.name, 'tier', r.tier, 'qty', (m.res ->> r.id)::int) order by r.sort, r.name)
                       from public.resources r where m.res ? r.id), '[]'::json),
    'post', m.post, 'post_name', (select p.name from public.mail_posts() p where p.id = m.post limit 1),
    'from_post', m.from_post,
    'sent_at', m.sent_at, 'arrives_at', m.arrives_at, 'arrived', m.arrives_at <= now(),
    'read', m.read_at is not null, 'collected', m.collected_at is not null, 'returned', m.returned,
    'expires_at', case when m.post is not null and m.collected_at is null and not m.returned
                       then m.arrives_at + make_interval(days => public.mail_keep_days()) end,
    'mine', m.to_id = me)
$$;

-- Inbox, sent mail on the road, the posts, and whether I stand at one.
create or replace function public.mail_state() returns json
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then return null; end if;
  perform public.mail_settle(c.id);
  return json_build_object(
    'here', (select json_build_object('id', p.id, 'name', p.name) from public.mail_posts() p where p.id = c.location limit 1),
    'posts', coalesce((select json_agg(json_build_object('id', p.id, 'name', p.name, 'region', p.region, 'region_name', p.region_name) order by p.region_name, p.name)
                         from public.mail_posts() p), '[]'::json),
    'inbox', coalesce((select json_agg(public.mail_json(m, c.id) order by m.arrives_at desc)
                         from (select * from public.mail where to_id = c.id and not hidden_to and arrives_at <= now()
                                order by arrives_at desc limit 100) m), '[]'::json),
    'sent', coalesce((select json_agg(public.mail_json(m, c.id) order by m.sent_at desc)
                        from (select * from public.mail where from_id = c.id and not hidden_from
                                and (arrives_at > now() or (collected_at is null and post is not null and not returned))
                               order by sent_at desc limit 50) m), '[]'::json),
    'sent_today', (select count(*) from public.mail where from_id = c.id and sent_at > now() - interval '1 day' and not returned),
    'daily_max', public.mail_daily_max(), 'max_stacks', public.mail_max_stacks(),
    'letter_fee', public.mail_letter_fee(), 'stack_fee', 2, 'parcel_base_fee', 10, 'keep_days', public.mail_keep_days());
end $$;

-- Unread mail that has arrived (cheap poll for the tab dot).
create or replace function public.mail_count() returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from public.mail
   where to_id = (public.my_character()).id and not hidden_to and arrives_at <= now()
     and (read_at is null or (post is not null and collected_at is null))
$$;

create or replace function public.mail_send(p_to text, p_subject text, p_body text, p_post text default null,
                                            p_items bigint[] default '{}', p_res jsonb default '{}', p_gold int default 0) returns json
language plpgsql security definer set search_path = public as $$
declare
  c public.characters := public.my_character(); t public.characters; m public.mail;
  ids bigint[]; bad text; rs jsonb := '{}'; k text; q int; stacks int; fee int; parcel boolean; g int := coalesce(p_gold, 0);
  subj text := left(trim(coalesce(p_subject, '')), 60); body text := left(trim(coalesce(p_body, '')), 1000);
  rows jsonb;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if not public.mail_is_post(c.location) then
    raise exception 'You can only send mail from a post in a city or village' using detail = public.err_ev('e_mail_not_at_post', '[]'::jsonb);
  end if;
  select * into t from public.characters where lower(name) = lower(trim(p_to));
  if t.id is null then raise exception 'No hero is called %', trim(p_to) using detail = public.err_ev('e_no_hero_called', jsonb_build_array(trim(p_to))); end if;
  if t.id <> c.id and public.blocked_between(c.id, t.id) then
    raise exception 'You can''t contact % (blocked)', t.name using detail = public.err_ev('e_blocked_hero', jsonb_build_array(t.name));
  end if;
  if (select count(*) from public.mail where from_id = c.id and sent_at > now() - interval '1 day' and not returned) >= public.mail_daily_max() then
    raise exception 'You can send at most % letters and parcels a day', public.mail_daily_max() using detail = public.err_ev('e_mail_daily_max', jsonb_build_array(public.mail_daily_max()));
  end if;

  ids := coalesce((select array_agg(distinct x) from unnest(coalesce(p_items, '{}')) x), '{}');
  for k, q in select key, (value #>> '{}')::int from jsonb_each(coalesce(p_res, '{}')) loop
    if q > 0 then rs := rs || jsonb_build_object(k, q); end if;
  end loop;
  stacks := cardinality(ids) + (select count(*) from jsonb_object_keys(rs));
  if g < 0 then g := 0; end if;
  parcel := stacks > 0 or g > 0;
  if not parcel and subj = '' and body = '' then
    raise exception 'Write something first' using detail = public.err_ev('e_mail_empty', '[]'::jsonb);
  end if;
  if stacks > public.mail_max_stacks() then
    raise exception 'A parcel holds at most % stacks', public.mail_max_stacks() using detail = public.err_ev('e_mail_too_many_stacks', jsonb_build_array(public.mail_max_stacks()));
  end if;
  if parcel and (p_post is null or not public.mail_is_post(p_post)) then
    raise exception 'Pick the post where the parcel should wait' using detail = public.err_ev('e_mail_pick_post', '[]'::jsonb);
  end if;
  fee := case when parcel then public.mail_parcel_fee(stacks) else public.mail_letter_fee() end;
  if c.gold < fee + g then
    raise exception 'You need % gold for this (% postage)', fee + g, fee using detail = public.err_ev('e_mail_need_gold', jsonb_build_array(fee + g, fee));
  end if;

  select string_agg(coalesce(tt.name, x::text), ', ') into bad
    from unnest(ids) x left join public.inventory i on i.id = x left join public.item_templates tt on tt.id = i.item_id
   where i.id is null or i.character_id <> c.id or i.equipped or i.locked
      or exists (select 1 from public.character_runes cr where cr.socketed_in = i.id);
  if bad is not null then
    raise exception 'You can''t send these (worn, locked, holding runes or gone): %', bad using detail = public.err_ev('e_mail_bad_items', jsonb_build_array(bad));
  end if;
  for k, q in select key, (value #>> '{}')::int from jsonb_each(rs) loop
    if not exists (select 1 from public.resources where id = k) then
      raise exception 'Unknown material' using detail = public.err_ev('e_unknown_material', '[]'::jsonb);
    end if;
    perform public.res_take(c.id, k, q);
  end loop;

  select coalesce(jsonb_agg(to_jsonb(i) order by i.id), '[]') into rows from public.inventory i where i.id = any(ids);
  delete from public.inventory where id = any(ids);
  update public.characters set gold = gold - fee - g where id = c.id;
  insert into public.mail (from_id, from_name, to_id, subject, body, gold, items, res, post, from_post, arrives_at)
  values (c.id, c.name, t.id, subj, body, g, rows, rs,
          case when parcel then p_post end, c.location,
          now() + make_interval(secs => case when parcel then public.mail_parcel_secs(c.location, p_post) else 60 end))
  returning * into m;
  return json_build_object('id', m.id, 'arrives_at', m.arrives_at, 'fee', fee, 'parcel', parcel);
end $$;

create or replace function public.mail_read(p_id bigint) returns void
language sql security definer set search_path = public as $$
  update public.mail set read_at = coalesce(read_at, now())
   where id = p_id and to_id = (public.my_character()).id and arrives_at <= now()
$$;

-- Take a parcel at the post where it waits.
create or replace function public.mail_collect(p_id bigint) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); m public.mail; n int; need int; k text; q int;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into m from public.mail where id = p_id and to_id = c.id and arrives_at <= now() and collected_at is null for update;
  if m.id is null or m.post is null then raise exception 'That parcel is gone' using detail = public.err_ev('e_mail_parcel_gone', '[]'::jsonb); end if;
  if c.location is distinct from m.post then
    raise exception 'This parcel waits at %', (select name from public.mail_posts() where id = m.post limit 1)
      using detail = public.err_ev('e_mail_parcel_waits_at', jsonb_build_array((select name from public.mail_posts() where id = m.post limit 1)));
  end if;
  n := jsonb_array_length(m.items);
  if public.bag_used(c.id) + n > public.bag_capacity(c.id) then
    raise exception 'Your bag needs % free slots', n using detail = public.err_ev('e_mail_bag_full', jsonb_build_array(n));
  end if;
  need := coalesce((select sum((value #>> '{}')::int) from jsonb_each(m.res)), 0);
  if need > 0 and public.res_cap(c.id) - public.res_used(c.id) < need then
    raise exception 'Your resource bag needs room for % more', need using detail = public.err_ev('e_mail_res_full', jsonb_build_array(need));
  end if;
  insert into public.inventory overriding system value
  select (jsonb_populate_record(null::public.inventory, e || jsonb_build_object('character_id', c.id, 'equipped', false))).*
    from jsonb_array_elements(m.items) e;
  for k, q in select key, (value #>> '{}')::int from jsonb_each(m.res) loop
    perform public.res_add(c.id, k, q);
  end loop;
  update public.characters set gold = gold + m.gold where id = c.id;
  update public.mail set collected_at = now(), read_at = coalesce(read_at, now()) where id = m.id;
  perform public.write_log(c.id, 'loot', format('You collected a parcel from %s: %s item(s), %s material stack(s) and %s gold.',
    m.from_name, n, (select count(*) from jsonb_object_keys(m.res)), m.gold));
  select * into m from public.mail where id = m.id;
  return public.mail_json(m, c.id);
end $$;

-- Refuse a parcel: it goes back to the sender's post at once, free.
create or replace function public.mail_return(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); m public.mail;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into m from public.mail where id = p_id and to_id = c.id and arrives_at <= now() and collected_at is null for update;
  if m.id is null or m.post is null then raise exception 'That parcel is gone' using detail = public.err_ev('e_mail_parcel_gone', '[]'::jsonb); end if;
  if m.returned or m.from_id is null or m.from_id = c.id then
    raise exception 'This parcel can''t go back' using detail = public.err_ev('e_mail_cant_return', '[]'::jsonb);
  end if;
  update public.mail
     set to_id = m.from_id, from_id = c.id, from_name = c.name, post = m.from_post, from_post = m.post,
         returned = true, read_at = null, hidden_to = false, hidden_from = false, sent_at = now(),
         arrives_at = now() + make_interval(secs => public.mail_parcel_secs(m.post, m.from_post))
   where id = m.id;
end $$;

-- Hide a letter or a collected parcel from my inbox (or a sent one from my list).
create or replace function public.mail_delete(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); m public.mail;
begin
  select * into m from public.mail where id = p_id and (to_id = c.id or from_id = c.id);
  if m.id is null then return; end if;
  if m.to_id = c.id then
    if m.post is not null and m.collected_at is null then
      raise exception 'Collect or send back the parcel first' using detail = public.err_ev('e_mail_collect_first', '[]'::jsonb);
    end if;
    update public.mail set hidden_to = true where id = m.id;
  else
    update public.mail set hidden_from = true where id = m.id;
  end if;
  delete from public.mail where id = m.id and hidden_to and (hidden_from or from_id is null)
    and (post is null or collected_at is not null);
end $$;

revoke all on function public.mail_posts() from public, anon, authenticated;
revoke all on function public.mail_is_post(text) from public, anon, authenticated;
revoke all on function public.mail_parcel_secs(text, text) from public, anon, authenticated;
revoke all on function public.mail_settle(uuid) from public, anon, authenticated;
revoke all on function public.mail_json(public.mail, uuid) from public, anon, authenticated;
revoke all on function public.mail_state() from public, anon;
revoke all on function public.mail_count() from public, anon;
revoke all on function public.mail_send(text, text, text, text, bigint[], jsonb, int) from public, anon;
revoke all on function public.mail_read(bigint) from public, anon;
revoke all on function public.mail_collect(bigint) from public, anon;
revoke all on function public.mail_return(bigint) from public, anon;
revoke all on function public.mail_delete(bigint) from public, anon;
grant execute on function public.mail_state() to authenticated;
grant execute on function public.mail_count() to authenticated;
grant execute on function public.mail_send(text, text, text, text, bigint[], jsonb, int) to authenticated;
grant execute on function public.mail_read(bigint) to authenticated;
grant execute on function public.mail_collect(bigint) to authenticated;
grant execute on function public.mail_return(bigint) to authenticated;
grant execute on function public.mail_delete(bigint) to authenticated;
