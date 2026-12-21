-- v0.32.8: diplomacy between guilds, stage 1 of the war and diplomacy design (Arsen, 2026-12-21).
-- Re-runnable.
--
-- Every pair of guilds now has one relation: Allied, Pact or Neutral (wars and truces come in stage 2).
-- * Alliances: up to 4 guilds (combat_tune alliance_max), and only for a set term (Arsen, 2026-12-21 17:29 UTC: "Alliance
--   size up to 4 and only for limited time"): 7 or 14 days, chosen in the offer. A guild leader offers, the other leader
--   accepts. If one of the two is already in an alliance, the other joins it until that alliance's term ends; two
--   guilds that are both in alliances cannot merge them. When the term ends the alliance ends (Standing +2 to each
--   guild still in it); the guilds can swear a new one.
--   Guilds of two kingdoms at war on a front cannot be in one alliance (independent guilds can ally with anyone).
--   Leaving takes 24 hours' notice (alliance_leave_hours) and can be taken back before then. An alliance left with
--   one guild ends. The founding guild's leader names it and picks its colour.
-- * Pacts: 3 or 7 days of non-aggression, made by both leaders. They matter once wars arrive in stage 2 (no war
--   between the two while it lasts). A pact that runs its course adds 2 Standing to both guilds.
-- * Standing: 0-100 per guild, starting at 50, shown to everyone. Stage 2 makes war costs depend on it.
-- * Offers last 24 hours. Sending the offer the other guild has already sent you accepts theirs.
-- Player RPCs: diplo_state(), diplo_offer(p_guild, p_kind, p_days), diplo_answer(p_offer, p_accept),
-- diplo_cancel(p_offer), alliance_leave(p_stay), alliance_rename(p_name, p_color).
-- Helpers: guild_relation(a, b), diplo_settle(), diplo_front_clash(a, b), guild_alliance(g).

insert into public.combat_tune (key, val, note) values
  ('alliance_max', 4, 'diplomacy: most guilds in one alliance'),
  ('alliance_leave_hours', 24, 'diplomacy: notice in hours before a guild leaves its alliance'),
  ('diplo_offer_hours', 24, 'diplomacy: hours an alliance or pact offer stays open'),
  ('standing_pact_kept', 2, 'diplomacy: Standing both guilds gain when a pact runs its course')
on conflict (key) do nothing;

alter table public.guilds add column if not exists standing int not null default 50;
alter table public.guilds add column if not exists oathbreaker_until timestamptz;

create table if not exists public.alliances (
  id bigserial primary key,
  name text not null,
  color text not null default '#4a7fc9',
  founder uuid references public.guilds(id) on delete set null,
  created_at timestamptz not null default now(),
  ends_at timestamptz not null default now() + interval '7 days'
);
alter table public.alliances add column if not exists ends_at timestamptz not null default now() + interval '7 days';
update public.combat_tune set val = 4 where key = 'alliance_max' and val = 3;

create table if not exists public.alliance_members (
  guild_id uuid primary key references public.guilds(id) on delete cascade,
  alliance_id bigint not null references public.alliances(id) on delete cascade,
  joined_at timestamptz not null default now(),
  leaving_at timestamptz
);
create index if not exists alliance_members_alliance on public.alliance_members (alliance_id);

create table if not exists public.guild_pacts (
  id bigserial primary key,
  a uuid not null references public.guilds(id) on delete cascade,
  b uuid not null references public.guilds(id) on delete cascade,
  made_at timestamptz not null default now(),
  ends_at timestamptz not null,
  check (a < b)
);
create unique index if not exists guild_pacts_pair on public.guild_pacts (a, b);

create table if not exists public.diplo_offers (
  id bigserial primary key,
  kind text not null check (kind in ('alliance', 'pact')),
  from_guild uuid not null references public.guilds(id) on delete cascade,
  to_guild uuid not null references public.guilds(id) on delete cascade,
  days int,
  sent_by uuid references public.characters(id) on delete set null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null
);
create unique index if not exists diplo_offers_pair on public.diplo_offers (from_guild, to_guild, kind);
create index if not exists diplo_offers_to on public.diplo_offers (to_guild);

alter table public.alliances enable row level security;
alter table public.alliance_members enable row level security;
alter table public.guild_pacts enable row level security;
alter table public.diplo_offers enable row level security;
revoke all on public.alliances, public.alliance_members, public.guild_pacts, public.diplo_offers from anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.guild_alliance(p_guild uuid) returns bigint
language sql stable security definer set search_path = public as $$
  select alliance_id from public.alliance_members where guild_id = p_guild
$$;

-- 'self', 'allied', 'pact' or 'neutral' (stage 2 adds 'war' and 'truce').
create or replace function public.guild_relation(p_a uuid, p_b uuid) returns text
language sql stable security definer set search_path = public as $$
  select case
    when p_a = p_b then 'self'
    when exists (select 1 from public.alliance_members x join public.alliance_members y using (alliance_id)
                  where x.guild_id = p_a and y.guild_id = p_b) then 'allied'
    when exists (select 1 from public.guild_pacts p where p.a = least(p_a, p_b) and p.b = greatest(p_a, p_b)
                  and p.ends_at > now()) then 'pact'
    else 'neutral' end
$$;

-- True when the two guilds serve kingdoms that are at war with each other on a front.
create or replace function public.diplo_front_clash(p_a uuid, p_b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((
    select exists (select 1 from public.war_fronts f
                    where (f.a = ga.side and f.b = gb.side) or (f.a = gb.side and f.b = ga.side))
      from public.guilds ga, public.guilds gb
     where ga.id = p_a and gb.id = p_b
       and not ga.independent and not gb.independent and ga.side is not null and gb.side is not null), false)
$$;

-- Ends what has run out: offers, pacts and alliance terms (Standing to each guild), alliance leaves, alliances of one guild.
create or replace function public.diplo_settle() returns void
language plpgsql security definer set search_path = public as $$
declare p record; l record; ga public.guilds; gb public.guilds; k int := public.ct('standing_pact_kept')::int;
begin
  delete from public.diplo_offers where expires_at <= now();
  for p in delete from public.guild_pacts where ends_at <= now() returning a, b loop
    update public.guilds set standing = least(100, standing + k) where id in (p.a, p.b);
    select * into ga from public.guilds where id = p.a;
    select * into gb from public.guilds where id = p.b;
    perform public.guild_note(p.a, format('Our pact with %s [%s] has run its course. Standing +%s.', gb.name, gb.tag, k));
    perform public.guild_note(p.b, format('Our pact with %s [%s] has run its course. Standing +%s.', ga.name, ga.tag, k));
  end loop;
  for l in delete from public.alliance_members where leaving_at is not null and leaving_at <= now()
           returning guild_id, alliance_id loop
    select * into ga from public.guilds where id = l.guild_id;
    perform public.guild_note(l.guild_id, format('We have left the %s.', (select name from public.alliances where id = l.alliance_id)));
    perform public.guild_note(m.guild_id, format('%s [%s] has left the alliance.', ga.name, ga.tag))
       from public.alliance_members m where m.alliance_id = l.alliance_id;
  end loop;
  -- An alliance's term runs out.
  for l in select a.id, a.name from public.alliances a where a.ends_at <= now() loop
    update public.guilds set standing = least(100, standing + k)
     where id in (select guild_id from public.alliance_members where alliance_id = l.id);
    perform public.guild_note(m.guild_id, format('The %s has ended: its term is over. Standing +%s.', l.name, k))
       from public.alliance_members m where m.alliance_id = l.id;
    delete from public.alliances where id = l.id;
  end loop;
  -- An alliance needs two guilds.
  for l in select a.id, a.name from public.alliances a
            where (select count(*) from public.alliance_members m where m.alliance_id = a.id) < 2 loop
    perform public.guild_note(m.guild_id, format('The %s has ended: no other guild is left in it.', l.name))
       from public.alliance_members m where m.alliance_id = l.id;
    delete from public.alliances where id = l.id;
  end loop;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- What the Diplomacy page shows
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.diplo_state() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; m public.guild_members; g public.guilds; aid bigint;
begin
  perform public.diplo_settle();
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into m from public.guild_members where character_id = c.id;
  if m.guild_id is null then return jsonb_build_object('guild', null); end if;
  select * into g from public.guilds where id = m.guild_id;
  aid := public.guild_alliance(g.id);
  return jsonb_build_object(
    'guild', g.id, 'rank', m.rank, 'standing', g.standing,
    'alliance_max', public.ct('alliance_max')::int,
    'leave_hours', public.ct('alliance_leave_hours')::int,
    'alliance', (select jsonb_build_object('id', a.id, 'name', a.name, 'color', a.color, 'founder', a.founder, 'ends_at', a.ends_at,
                   'members', (select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'tag', x.tag, 'color', x.color,
                                 'side', x.side, 'independent', x.independent, 'standing', x.standing,
                                 'joined_at', am.joined_at, 'leaving_at', am.leaving_at) order by am.joined_at)
                                 from public.alliance_members am join public.guilds x on x.id = am.guild_id
                                where am.alliance_id = a.id))
                  from public.alliances a where a.id = aid),
    'pacts', (select coalesce(jsonb_agg(jsonb_build_object('guild', x.id, 'name', x.name, 'tag', x.tag, 'color', x.color,
                'made_at', p.made_at, 'ends_at', p.ends_at) order by p.ends_at), '[]'::jsonb)
                from public.guild_pacts p join public.guilds x on x.id = case when p.a = g.id then p.b else p.a end
               where (p.a = g.id or p.b = g.id) and p.ends_at > now()),
    'offers_in', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'kind', o.kind, 'days', o.days,
                    'guild', x.id, 'name', x.name, 'tag', x.tag, 'color', x.color, 'standing', x.standing,
                    'created_at', o.created_at, 'expires_at', o.expires_at) order by o.created_at), '[]'::jsonb)
                    from public.diplo_offers o join public.guilds x on x.id = o.from_guild where o.to_guild = g.id),
    'offers_out', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'kind', o.kind, 'days', o.days,
                    'guild', x.id, 'name', x.name, 'tag', x.tag, 'color', x.color,
                    'created_at', o.created_at, 'expires_at', o.expires_at) order by o.created_at), '[]'::jsonb)
                    from public.diplo_offers o join public.guilds x on x.id = o.to_guild where o.from_guild = g.id),
    'guilds', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'tag', x.tag, 'color', x.color,
                 'side', x.side, 'independent', x.independent, 'standing', x.standing,
                 'members', (select count(*) from public.guild_members gm where gm.guild_id = x.id),
                 'lands', (select count(*) from public.regions r where r.owner_kind = 'guild' and r.owner_ref = x.id::text),
                 'alliance', (select a.name from public.alliance_members am join public.alliances a on a.id = am.alliance_id
                               where am.guild_id = x.id),
                 'relation', public.guild_relation(g.id, x.id),
                 'front_clash', public.diplo_front_clash(g.id, x.id))
               order by (select count(*) from public.regions r where r.owner_kind = 'guild' and r.owner_ref = x.id::text) desc, x.name), '[]'::jsonb)
                 from public.guilds x where x.id <> g.id));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Offers
-- ---------------------------------------------------------------------------------------------------------------
-- Checks that an alliance between the two may be made now; returns the alliance the pair would share (or null).
create or replace function public.diplo_alliance_check(p_a uuid, p_b uuid) returns bigint
language plpgsql stable security definer set search_path = public as $$
declare fa bigint := public.guild_alliance(p_a); fb bigint := public.guild_alliance(p_b); target bigint; n int;
  bad text;
begin
  if fa is not null and fa is not distinct from fb then
    raise exception 'You are already allies' using detail = public.err_ev('e_diplo_allied', '[]'::jsonb);
  end if;
  if fa is not null and fb is not null then
    raise exception 'Both guilds are already in alliances' using detail = public.err_ev('e_diplo_both_allied', '[]'::jsonb);
  end if;
  if exists (select 1 from public.alliance_members where guild_id in (p_a, p_b) and leaving_at is not null) then
    raise exception 'A guild that is leaving its alliance cannot make a new one' using detail = public.err_ev('e_diplo_leaving', '[]'::jsonb);
  end if;
  target := coalesce(fa, fb);
  n := case when target is null then 2 else (select count(*) from public.alliance_members where alliance_id = target) + 1 end;
  if n > public.ct('alliance_max') then
    raise exception 'An alliance holds at most % guilds', public.ct('alliance_max')::int
      using detail = public.err_ev('e_diplo_alliance_full', jsonb_build_array(public.ct('alliance_max')::int));
  end if;
  -- No two guilds of the alliance-to-be may serve kingdoms at war on a front.
  select x.name into bad
    from public.guilds x, public.guilds y,
         (select guild_id id from public.alliance_members where alliance_id = target union select p_a union select p_b) sx,
         (select guild_id id from public.alliance_members where alliance_id = target union select p_a union select p_b) sy
   where x.id = sx.id and y.id = sy.id and x.id < y.id and public.diplo_front_clash(x.id, y.id)
   limit 1;
  if bad is not null then
    raise exception 'Guilds of two kingdoms at war on a front cannot be allies (%)', bad
      using detail = public.err_ev('e_diplo_front', jsonb_build_array(bad));
  end if;
  return target;
end $$;

create or replace function public.diplo_accept(o public.diplo_offers) returns void
language plpgsql security definer set search_path = public as $$
declare ga public.guilds; gb public.guilds; target bigint; aname text;
begin
  select * into ga from public.guilds where id = o.from_guild;
  select * into gb from public.guilds where id = o.to_guild;
  if o.kind = 'alliance' then
    target := public.diplo_alliance_check(ga.id, gb.id);
    if target is null then
      aname := format('%s-%s Alliance', ga.tag, gb.tag);
      insert into public.alliances (name, color, founder, ends_at)
      values (aname, ga.color, ga.id, now() + make_interval(days => coalesce(o.days, 7))) returning id into target;
      insert into public.alliance_members (guild_id, alliance_id) values (ga.id, target), (gb.id, target);
    else
      select name into aname from public.alliances where id = target;
      insert into public.alliance_members (guild_id, alliance_id)
        select x, target from unnest(array[ga.id, gb.id]) x
         where not exists (select 1 from public.alliance_members where guild_id = x);
    end if;
    -- Allies need no pact.
    delete from public.guild_pacts p where p.a in (select guild_id from public.alliance_members where alliance_id = target)
                                       and p.b in (select guild_id from public.alliance_members where alliance_id = target);
    delete from public.diplo_offers d where d.kind = 'alliance'
       and ((d.from_guild = ga.id and d.to_guild = gb.id) or (d.from_guild = gb.id and d.to_guild = ga.id));
    perform public.guild_note(m.guild_id, format('%s [%s] and %s [%s] are allies now, in the %s, until %s.', ga.name, ga.tag, gb.name, gb.tag, aname,
                                to_char((select ends_at from public.alliances where id = target), 'DD Mon HH24:MI "UTC"')))
       from public.alliance_members m where m.alliance_id = target;
    perform public.system_chat(format('%s [%s] and %s [%s] have sworn an alliance: the %s.', ga.name, ga.tag, gb.name, gb.tag, aname));
  else
    if public.guild_relation(ga.id, gb.id) = 'allied' then
      raise exception 'You are already allies' using detail = public.err_ev('e_diplo_allied', '[]'::jsonb);
    end if;
    insert into public.guild_pacts (a, b, ends_at)
    values (least(ga.id, gb.id), greatest(ga.id, gb.id), now() + make_interval(days => o.days))
    on conflict (a, b) do update set made_at = now(), ends_at = excluded.ends_at;
    delete from public.diplo_offers d where d.kind = 'pact'
       and ((d.from_guild = ga.id and d.to_guild = gb.id) or (d.from_guild = gb.id and d.to_guild = ga.id));
    perform public.guild_note(ga.id, format('We made a pact with %s [%s] for %s days.', gb.name, gb.tag, o.days));
    perform public.guild_note(gb.id, format('We made a pact with %s [%s] for %s days.', ga.name, ga.tag, o.days));
  end if;
end $$;

create or replace function public.diplo_offer(p_guild uuid, p_kind text, p_days int default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; g public.guilds; t public.guilds; back public.diplo_offers; oid bigint;
begin
  perform public.diplo_settle();
  m := public.guild_require('leader');
  select * into g from public.guilds where id = m.guild_id;
  select * into t from public.guilds where id = p_guild;
  if t.id is null then raise exception 'That guild does not exist' using detail = public.err_ev('e_diplo_no_guild', '[]'::jsonb); end if;
  if t.id = g.id then raise exception 'That is your own guild' using detail = public.err_ev('e_diplo_self', '[]'::jsonb); end if;
  if p_kind not in ('alliance', 'pact') then
    raise exception 'Unknown offer' using detail = public.err_ev('e_diplo_kind', '[]'::jsonb);
  end if;
  if p_kind = 'pact' then
    if p_days is null or p_days not in (3, 7) then
      raise exception 'A pact lasts 3 or 7 days' using detail = public.err_ev('e_diplo_days', '[]'::jsonb);
    end if;
    if public.guild_relation(g.id, t.id) = 'allied' then
      raise exception 'You are already allies' using detail = public.err_ev('e_diplo_allied', '[]'::jsonb);
    end if;
  else
    if p_days is null or p_days not in (7, 14) then
      raise exception 'An alliance is sworn for 7 or 14 days' using detail = public.err_ev('e_diplo_ally_days', '[]'::jsonb);
    end if;
    perform public.diplo_alliance_check(g.id, t.id);
  end if;
  -- They already offered the same: take it.
  select * into back from public.diplo_offers where from_guild = t.id and to_guild = g.id and kind = p_kind;
  if back.id is not null then
    perform public.diplo_accept(back);
    return jsonb_build_object('accepted', true);
  end if;
  if exists (select 1 from public.diplo_offers where from_guild = g.id and to_guild = t.id and kind = p_kind) then
    raise exception 'You have already sent them that offer' using detail = public.err_ev('e_diplo_offer_open', '[]'::jsonb);
  end if;
  insert into public.diplo_offers (kind, from_guild, to_guild, days, sent_by, expires_at)
  values (p_kind, g.id, t.id, p_days, m.character_id, now() + make_interval(hours => public.ct('diplo_offer_hours')::int))
  returning id into oid;
  if p_kind = 'alliance' then
    perform public.guild_note(t.id, format('%s [%s] offers us an alliance for %s days. Our leader can answer on the Diplomacy page.', g.name, g.tag, p_days));
    perform public.guild_note(g.id, format('We offered %s [%s] an alliance for %s days.', t.name, t.tag, p_days));
  else
    perform public.guild_note(t.id, format('%s [%s] offers us a pact for %s days. Our leader can answer on the Diplomacy page.', g.name, g.tag, p_days));
    perform public.guild_note(g.id, format('We offered %s [%s] a pact for %s days.', t.name, t.tag, p_days));
  end if;
  return jsonb_build_object('offer', oid);
end $$;

create or replace function public.diplo_answer(p_offer bigint, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; o public.diplo_offers; g public.guilds; f public.guilds;
begin
  perform public.diplo_settle();
  m := public.guild_require('leader');
  select * into o from public.diplo_offers where id = p_offer and to_guild = m.guild_id for update;
  if o.id is null then raise exception 'That offer is gone' using detail = public.err_ev('e_diplo_offer_gone', '[]'::jsonb); end if;
  if p_accept then
    perform public.diplo_accept(o);
  else
    delete from public.diplo_offers where id = o.id;
    select * into g from public.guilds where id = o.to_guild;
    select * into f from public.guilds where id = o.from_guild;
    perform public.guild_note(f.id, format('%s [%s] turned down our offer.', g.name, g.tag));
  end if;
end $$;

create or replace function public.diplo_cancel(p_offer bigint) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members;
begin
  m := public.guild_require('leader');
  delete from public.diplo_offers where id = p_offer and from_guild = m.guild_id;
  if not found then raise exception 'That offer is gone' using detail = public.err_ev('e_diplo_offer_gone', '[]'::jsonb); end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- The alliance
-- ---------------------------------------------------------------------------------------------------------------
-- Gives notice to leave (p_stay false) or takes the notice back (p_stay true).
create or replace function public.alliance_leave(p_stay boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; am public.alliance_members; g public.guilds; aname text; h int := public.ct('alliance_leave_hours')::int;
begin
  perform public.diplo_settle();
  m := public.guild_require('leader');
  select * into am from public.alliance_members where guild_id = m.guild_id for update;
  if am.guild_id is null then
    raise exception 'Your guild is in no alliance' using detail = public.err_ev('e_diplo_no_alliance', '[]'::jsonb);
  end if;
  select * into g from public.guilds where id = m.guild_id;
  select name into aname from public.alliances where id = am.alliance_id;
  if p_stay then
    update public.alliance_members set leaving_at = null where guild_id = g.id;
    perform public.guild_note(x.guild_id, format('%s [%s] stays in the %s.', g.name, g.tag, aname))
       from public.alliance_members x where x.alliance_id = am.alliance_id;
    return jsonb_build_object('leaving_at', null);
  end if;
  if am.leaving_at is not null then return jsonb_build_object('leaving_at', am.leaving_at); end if;
  update public.alliance_members set leaving_at = now() + make_interval(hours => h) where guild_id = g.id
  returning leaving_at into am.leaving_at;
  perform public.guild_note(x.guild_id, format('%s [%s] will leave the %s in %s hours.', g.name, g.tag, aname, h))
     from public.alliance_members x where x.alliance_id = am.alliance_id;
  return jsonb_build_object('leaving_at', am.leaving_at);
end $$;

-- The founding guild's leader (or, with the founder gone, the leader of the oldest member) names the alliance.
create or replace function public.alliance_rename(p_name text, p_color text default null) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; am public.alliance_members; a public.alliances; head uuid; nm text := btrim(coalesce(p_name, ''));
begin
  m := public.guild_require('leader');
  select * into am from public.alliance_members where guild_id = m.guild_id;
  if am.guild_id is null then
    raise exception 'Your guild is in no alliance' using detail = public.err_ev('e_diplo_no_alliance', '[]'::jsonb);
  end if;
  select * into a from public.alliances where id = am.alliance_id for update;
  head := coalesce((select a.founder where exists (select 1 from public.alliance_members where guild_id = a.founder and alliance_id = a.id)),
                   (select guild_id from public.alliance_members where alliance_id = a.id order by joined_at limit 1));
  if head is distinct from m.guild_id then
    raise exception 'Only the leader of the founding guild can name the alliance' using detail = public.err_ev('e_diplo_not_founder', '[]'::jsonb);
  end if;
  if nm !~ '^[A-Za-z0-9 ''-]{3,40}$' then
    raise exception 'An alliance name needs 3 to 40 English letters' using detail = public.err_ev('e_diplo_name', '[]'::jsonb);
  end if;
  update public.alliances set name = nm,
         color = case when p_color ~ '^#[0-9a-fA-F]{6}$' then p_color else color end
   where id = a.id;
  if nm <> a.name then
    perform public.guild_note(x.guild_id, format('Our alliance is now called the %s.', nm))
       from public.alliance_members x where x.alliance_id = a.id;
  end if;
end $$;

revoke all on function public.guild_alliance(uuid), public.guild_relation(uuid, uuid), public.diplo_front_clash(uuid, uuid),
  public.diplo_settle(), public.diplo_alliance_check(uuid, uuid), public.diplo_accept(public.diplo_offers)
  from public, anon, authenticated;
revoke all on function public.diplo_state(), public.diplo_offer(uuid, text, int), public.diplo_answer(bigint, boolean),
  public.diplo_cancel(bigint), public.alliance_leave(boolean), public.alliance_rename(text, text) from public, anon;
grant execute on function public.diplo_state(), public.diplo_offer(uuid, text, int), public.diplo_answer(bigint, boolean),
  public.diplo_cancel(bigint), public.alliance_leave(boolean), public.alliance_rename(text, text) to authenticated;

-- ---- Ukrainian (written by scripts/l10n0236/gen.mjs) ----
-- Interface, patch notes and journal lines (74)
with t(k, uk, src) as (values
  ('Diplomacy', 'Дипломатія', 'Diplomacy'),
  ('Standing goes up with kept pacts and alliances, and down for broken word. Low Standing will make wars dearer.', 'Репутація зростає з дотриманими пактами й союзами та падає через порушене слово. Низька репутація зробить війни дорожчими.', 'Standing goes up with kept pacts and alliances, and down for broken word. Low Standing will make wars dearer.'),
  ('Standing', 'Репутація', 'Standing'),
  ('Every guild is your ally, under a pact with you, or neutral. Allies stand together; a pact means no war between you while it lasts. Only the guild leader makes or answers offers; offers last a day.', 'Кожна гільдія — ваш союзник, у пакті з вами або нейтральна. Союзники стоять разом; пакт означає, що поки він діє, війни між вами немає. Лише ватажок гільдії робить пропозиції й відповідає на них; пропозиція діє добу.', 'Every guild is your ally, under a pact with you, or neutral. Allies stand together; a pact means no war between you while it lasts. Only the guild leader makes or answers offers; offers last a day.'),
  ('Offers to us', 'Пропозиції нам', 'Offers to us'),
  ('an alliance for {0} days', 'союз на {0} дн.', 'an alliance for {0} days'),
  ('a pact for {0} days', 'пакт на {0} дн.', 'a pact for {0} days'),
  ('offers {0}', 'пропонує {0}', 'offers {0}'),
  ('· Standing {0} · {1} left to answer', '· Репутація {0} · на відповідь лишилося {1}', '· Standing {0} · {1} left to answer'),
  ('Refuse', 'Відмовити', 'Refuse'),
  ('ends in {0} · {1}/{2} guilds', 'закінчиться через {0} · гільдій: {1}/{2}', 'ends in {0} · {1}/{2} guilds'),
  ('⚖ independent', '⚖ незалежна', '⚖ independent'),
  ('· Standing {0}', '· Репутація {0}', '· Standing {0}'),
  ('· leaves in {0}', '· виходить через {0}', '· leaves in {0}'),
  ('Alliance name (English letters)', 'Назва союзу (англійськими літерами)', 'Alliance name (English letters)'),
  ('Alliance colour', 'Колір союзу', 'Alliance colour'),
  ('Name and colour', 'Назва й колір', 'Name and colour'),
  ('Stay in the alliance', 'Лишитися в союзі', 'Stay in the alliance'),
  ('Leave the {0}? You leave in {1} hours and can change your mind until then.', 'Вийти з союзу «{0}»? Ви вийдете через {1} год і до того можете передумати.', 'Leave the {0}? You leave in {1} hours and can change your mind until then.'),
  ('Leave alliance', 'Вийти із союзу', 'Leave alliance'),
  ('Pacts', 'Пакти', 'Pacts'),
  ('· ends in {0}', '· закінчиться через {0}', '· ends in {0}'),
  ('Our offers', 'Наші пропозиції', 'Our offers'),
  ('Alliance for {0} days', 'Союз на {0} дн.', 'Alliance for {0} days'),
  ('Pact for {0} days', 'Пакт на {0} дн.', 'Pact for {0} days'),
  ('{0} to', '{0} для', '{0} to'),
  ('· waiting, {0} left', '· чекаємо, лишилося {0}', '· waiting, {0} left'),
  ('Withdraw', 'Відкликати', 'Withdraw'),
  ('Other guilds', 'Інші гільдії', 'Other guilds'),
  ('Alliance for', 'Союз на', 'Alliance for'),
  ('14 days', '14 днів', '14 days'),
  ('Pact for', 'Пакт на', 'Pact for'),
  ('No guild by that name.', 'Гільдії з такою назвою немає.', 'No guild by that name.'),
  ('No other guilds yet.', 'Інших гільдій ще немає.', 'No other guilds yet.'),
  ('· {0} members · {1} lands · Standing {2}', '· учасників: {0} · земель: {1} · Репутація {2}', '· {0} members · {1} lands · Standing {2}'),
  ('Your kingdoms are at war on a front', 'Ваші королівства воюють на фронті', 'Your kingdoms are at war on a front'),
  ('Offer sent', 'Пропозицію надіслано', 'Offer sent'),
  ('🤝 Alliance', '🤝 Союз', '🤝 Alliance'),
  ('📜 Pact', '📜 Пакт', '📜 Pact'),
  ('Show all {0} guilds', 'Показати всі гільдії ({0})', 'Show all {0} guilds'),
  ('Allied', 'Союзники', 'Allied'),
  ('Pact', 'Пакт', 'Pact'),
  ('Neutral', 'Нейтральні', 'Neutral'),
  ('Offer {0} [{1}] an alliance for {2} days?', 'Запропонувати {0} [{1}] союз на {2} дн.?', 'Offer {0} [{1}] an alliance for {2} days?'),
  ('Offer {0} [{1}] a pact for {2} days? Neither guild can declare war on the other while it lasts.', 'Запропонувати {0} [{1}] пакт на {2} дн.? Поки він діє, жодна з гільдій не може оголосити війну іншій.', 'Offer {0} [{1}] a pact for {2} days? Neither guild can declare war on the other while it lasts.'),
  ('🤝 Diplomacy: alliances, pacts and Standing', '🤝 Дипломатія: союзи, пакти й репутація', '🤝 Diplomacy: alliances, pacts and Standing'),
  ('Every pair of guilds is <strong>Allied</strong>, under a <strong>Pact</strong> or <strong>Neutral</strong>. The <strong>Diplomacy</strong> part of the Guild tab lists every other guild with its kingdom, members, lands, Standing and your relation to it. Only the guild <strong>leader</strong> makes and answers offers; an offer lasts a day.', 'Кожна пара гільдій — <strong>Союзники</strong>, у <strong>Пакті</strong> або <strong>Нейтральні</strong>. Розділ <strong>Дипломатія</strong> на вкладці Гільдії показує кожну іншу гільдію з її королівством, учасниками, землями, репутацією та вашими стосунками. Лише <strong>ватажок</strong> гільдії робить пропозиції й відповідає на них; пропозиція діє добу.', 'Every pair of guilds is <strong>Allied</strong>, under a <strong>Pact</strong> or <strong>Neutral</strong>. The <strong>Diplomacy</strong> part of the Guild tab lists every other guild with its kingdom, members, lands, Standing and your relation to it. Only the guild <strong>leader</strong> makes and answers offers; an offer lasts a day.'),
  ('<strong>Alliances</strong> are sworn for <strong>7 or 14 days</strong> and hold up to <strong>4 guilds</strong>. If one of the two guilds is already in an alliance, the other joins it until its term ends; two guilds that are both in alliances cannot merge them. When the term ends, the alliance ends and the guilds can swear a new one. The founding guild''s leader names the alliance and picks its colour. Leaving takes <strong>24 hours'' notice</strong>, which can be taken back; an alliance left with one guild ends.', '<strong>Союзи</strong> укладають на <strong>7 або 14 днів</strong>, і в них буває до <strong>4 гільдій</strong>. Якщо одна з двох гільдій уже в союзі, інша приєднується до нього до кінця його строку; дві гільдії, що обидві вже в союзах, не можуть їх об’єднати. Коли строк минає, союз закінчується, і гільдії можуть укласти новий. Ватажок гільдії-засновниці дає союзу назву й обирає колір. Вихід потребує <strong>попередження за 24 години</strong>, яке можна відкликати; союз, у якому лишилася одна гільдія, закінчується.', '<strong>Alliances</strong> are sworn for <strong>7 or 14 days</strong> and hold up to <strong>4 guilds</strong>. If one of the two guilds is already in an alliance, the other joins it until its term ends; two guilds that are both in alliances cannot merge them. When the term ends, the alliance ends and the guilds can swear a new one. The founding guild''s leader names the alliance and picks its colour. Leaving takes <strong>24 hours'' notice</strong>, which can be taken back; an alliance left with one guild ends.'),
  ('Guilds of two kingdoms <strong>at war on a front</strong> cannot be allies. Independent guilds can ally with anyone.', 'Гільдії двох королівств, що <strong>воюють на фронті</strong>, не можуть бути союзниками. Незалежні гільдії можуть укладати союз із будь-ким.', 'Guilds of two kingdoms <strong>at war on a front</strong> cannot be allies. Independent guilds can ally with anyone.'),
  ('<strong>Pacts</strong> last <strong>3 or 7 days</strong>. Once wars between guilds arrive, guilds under a pact cannot declare war on each other.', '<strong>Пакти</strong> діють <strong>3 або 7 днів</strong>. Коли з’являться війни між гільдіями, гільдії в пакті не зможуть оголосити війну одна одній.', '<strong>Pacts</strong> last <strong>3 or 7 days</strong>. Once wars between guilds arrive, guilds under a pact cannot declare war on each other.'),
  ('<strong>Standing</strong> (0 to 100, starting at 50) shows whether a guild keeps its word. Each pact or alliance that runs its course adds 2.', '<strong>Репутація</strong> (від 0 до 100, на початку 50) показує, чи тримає гільдія слово. Кожен пакт чи союз, що діяв до кінця строку, додає 2.', '<strong>Standing</strong> (0 to 100, starting at 50) shows whether a guild keeps its word. Each pact or alliance that runs its course adds 2.'),
  ('If a guild offers you exactly what you have already offered it, the two offers meet and it is done at once.', 'Якщо гільдія пропонує вам саме те, що ви вже запропонували їй, дві пропозиції зустрічаються, і угоду укладено одразу.', 'If a guild offers you exactly what you have already offered it, the two offers meet and it is done at once.'),
  ('Alliances and pacts', 'Союзи й пакти', 'Alliances and pacts'),
  ('Diplomacy between guilds, the first part of the new war system. The Guild tab has a Diplomacy part: every other guild with its kingdom, members, lands, Standing and your relation to it (Allied, Pact or Neutral).', 'Дипломатія між гільдіями — перша частина нової системи воєн. На вкладці Гільдії з’явився розділ Дипломатія: кожна інша гільдія з її королівством, учасниками, землями, репутацією та вашими стосунками (Союзники, Пакт чи Нейтральні).', 'Diplomacy between guilds, the first part of the new war system. The Guild tab has a Diplomacy part: every other guild with its kingdom, members, lands, Standing and your relation to it (Allied, Pact or Neutral).'),
  ('Alliances: a guild leader offers another guild an alliance for 7 or 14 days, and its leader accepts or refuses. Up to 4 guilds can be in one alliance; a guild that joins later stays until the term ends. When the term ends the alliance ends, and the guilds can swear a new one. Leaving takes 24 hours'' notice, which can be taken back. Guilds of two kingdoms at war on a front cannot be allies; independent guilds can ally with anyone. The founding guild''s leader names the alliance and picks its colour.', 'Союзи: ватажок гільдії пропонує іншій гільдії союз на 7 або 14 днів, а її ватажок приймає чи відмовляє. В одному союзі може бути до 4 гільдій; гільдія, що приєдналася пізніше, лишається до кінця строку. Коли строк минає, союз закінчується, і гільдії можуть укласти новий. Вихід потребує попередження за 24 години, яке можна відкликати. Гільдії двох королівств, що воюють на фронті, не можуть бути союзниками; незалежні гільдії можуть укладати союз із будь-ким. Ватажок гільдії-засновниці дає союзу назву й обирає колір.', 'Alliances: a guild leader offers another guild an alliance for 7 or 14 days, and its leader accepts or refuses. Up to 4 guilds can be in one alliance; a guild that joins later stays until the term ends. When the term ends the alliance ends, and the guilds can swear a new one. Leaving takes 24 hours'' notice, which can be taken back. Guilds of two kingdoms at war on a front cannot be allies; independent guilds can ally with anyone. The founding guild''s leader names the alliance and picks its colour.'),
  ('Pacts: two leaders agree on 3 or 7 days of peace. When wars come in the next part, guilds under a pact cannot declare war on each other.', 'Пакти: два ватажки домовляються про мир на 3 або 7 днів. Коли в наступній частині з’являться війни, гільдії в пакті не зможуть оголосити війну одна одній.', 'Pacts: two leaders agree on 3 or 7 days of peace. When wars come in the next part, guilds under a pact cannot declare war on each other.'),
  ('Standing: every guild has a Standing from 0 to 100, starting at 50. Each kept pact or alliance adds 2. Later, breaking your word will cost Standing, and low Standing will make wars dearer.', 'Репутація: кожна гільдія має репутацію від 0 до 100, на початку 50. Кожен дотриманий пакт чи союз додає 2. Згодом порушене слово коштуватиме репутації, а низька репутація зробить війни дорожчими.', 'Standing: every guild has a Standing from 0 to 100, starting at 50. Each kept pact or alliance adds 2. Later, breaking your word will cost Standing, and low Standing will make wars dearer.'),
  ('Offers last a day. If a guild offers you what you have already offered it, the two offers meet and it is done at once.', 'Пропозиції діють добу. Якщо гільдія пропонує вам те, що ви вже запропонували їй, дві пропозиції зустрічаються, і угоду укладено одразу.', 'Offers last a day. If a guild offers you what you have already offered it, the two offers meet and it is done at once.'),
  ('{0} [{1}] and {2} [{3}] are allies now, in the {4}, until {5}.', '{0} [{1}] і {2} [{3}] тепер союзники в союзі «{4}» до {5}.', '{0} [{1}] and {2} [{3}] are allies now, in the {4}, until {5}.'),
  ('{0} [{1}] and {2} [{3}] have sworn an alliance: the {4}.', '{0} [{1}] і {2} [{3}] уклали союз «{4}».', '{0} [{1}] and {2} [{3}] have sworn an alliance: the {4}.'),
  ('{0} [{1}] has left the alliance.', '{0} [{1}] вийшла із союзу.', '{0} [{1}] has left the alliance.'),
  ('{0} [{1}] offers us a pact for {2} days. Our leader can answer on the Diplomacy page.', '{0} [{1}] пропонує нам пакт на {2} дн. Наш ватажок може відповісти в розділі Дипломатія.', '{0} [{1}] offers us a pact for {2} days. Our leader can answer on the Diplomacy page.'),
  ('{0} [{1}] offers us an alliance for {2} days. Our leader can answer on the Diplomacy page.', '{0} [{1}] пропонує нам союз на {2} дн. Наш ватажок може відповісти в розділі Дипломатія.', '{0} [{1}] offers us an alliance for {2} days. Our leader can answer on the Diplomacy page.'),
  ('{0} [{1}] stays in the {2}.', '{0} [{1}] лишається в союзі «{2}».', '{0} [{1}] stays in the {2}.'),
  ('{0} [{1}] turned down our offer.', '{0} [{1}] відхилила нашу пропозицію.', '{0} [{1}] turned down our offer.'),
  ('{0} [{1}] will leave the {2} in {3} hours.', '{0} [{1}] вийде із союзу «{2}» через {3} год.', '{0} [{1}] will leave the {2} in {3} hours.'),
  ('Our alliance is now called the {0}.', 'Наш союз тепер називається «{0}».', 'Our alliance is now called the {0}.'),
  ('Our pact with {0} [{1}] has run its course. Standing +{2}.', 'Наш пакт із {0} [{1}] діяв до кінця строку. Репутація +{2}.', 'Our pact with {0} [{1}] has run its course. Standing +{2}.'),
  ('The {0} has ended: its term is over. Standing +{1}.', 'Союз «{0}» закінчився: строк минув. Репутація +{1}.', 'The {0} has ended: its term is over. Standing +{1}.'),
  ('The {0} has ended: no other guild is left in it.', 'Союз «{0}» закінчився: у ньому не лишилося інших гільдій.', 'The {0} has ended: no other guild is left in it.'),
  ('We have left the {0}.', 'Ми вийшли із союзу «{0}».', 'We have left the {0}.'),
  ('We made a pact with {0} [{1}] for {2} days.', 'Ми уклали пакт із {0} [{1}] на {2} дн.', 'We made a pact with {0} [{1}] for {2} days.'),
  ('We offered {0} [{1}] a pact for {2} days.', 'Ми запропонували {0} [{1}] пакт на {2} дн.', 'We offered {0} [{1}] a pact for {2} days.'),
  ('We offered {0} [{1}] an alliance for {2} days.', 'Ми запропонували {0} [{1}] союз на {2} дн.', 'We offered {0} [{1}] an alliance for {2} days.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.32.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (15)
with t(k, uk, src) as (values
  ('e_diplo_alliance_full', 'У союзі буває щонайбільше {0} гільдій', 'An alliance holds at most {0} guilds'),
  ('e_diplo_allied', 'Ви вже союзники', 'You are already allies'),
  ('e_diplo_ally_days', 'Союз укладають на 7 або 14 днів', 'An alliance is sworn for 7 or 14 days'),
  ('e_diplo_both_allied', 'Обидві гільдії вже в союзах', 'Both guilds are already in alliances'),
  ('e_diplo_days', 'Пакт діє 3 або 7 днів', 'A pact lasts 3 or 7 days'),
  ('e_diplo_front', 'Гільдії двох королівств, що воюють на фронті, не можуть бути союзниками ({0})', 'Guilds of two kingdoms at war on a front cannot be allies ({0})'),
  ('e_diplo_kind', 'Невідома пропозиція', 'Unknown offer'),
  ('e_diplo_leaving', 'Гільдія, що виходить зі свого союзу, не може укласти новий', 'A guild that is leaving its alliance cannot make a new one'),
  ('e_diplo_name', 'Назва союзу — від 3 до 40 англійських літер', 'An alliance name needs 3 to 40 English letters'),
  ('e_diplo_no_alliance', 'Ваша гільдія не в союзі', 'Your guild is in no alliance'),
  ('e_diplo_no_guild', 'Такої гільдії немає', 'That guild does not exist'),
  ('e_diplo_not_founder', 'Назву союзу дає лише ватажок гільдії-засновниці', 'Only the leader of the founding guild can name the alliance'),
  ('e_diplo_offer_gone', 'Цієї пропозиції вже немає', 'That offer is gone'),
  ('e_diplo_offer_open', 'Ви вже надіслали їм таку пропозицію', 'You have already sent them that offer'),
  ('e_diplo_self', 'Це ваша власна гільдія', 'That is your own guild')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.32.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
