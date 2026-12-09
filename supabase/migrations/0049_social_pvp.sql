-- v0.7.2: players nearby, guild invites and PvP (stage 6 of the second update).
-- * Heroes see who else stands in the same place (seen in the last 5 minutes) and can invite them to a
--   party or (officers) to their guild.
-- * PvP: challenge a hero standing here. Your side is you plus your party members who are here; their side is
--   them plus their party members who are here. So 1v1, party vs one and party vs party all come from the
--   same challenge. They accept or refuse; an optional gold stake goes to the winners.
-- * The fight is resolved at once, round by round, from both sides' real stats (attack, armour, resistances,
--   crit, dodge, speed, double strikes, lifesteal). Nobody dies: losers drop to 1 HP, everyone keeps what HP
--   they have left. Numbers are guesses to tune.

alter table public.characters add column if not exists seen_at timestamptz;
alter table public.characters add column if not exists pvp_wins int not null default 0;
alter table public.characters add column if not exists pvp_losses int not null default 0;
create index if not exists characters_location_seen on public.characters (location, seen_at);

-- ---------------------------------------------------------------------------
-- Who is here
-- ---------------------------------------------------------------------------
create or replace function public.nearby_window() returns interval language sql immutable as $$ select interval '5 minutes' $$;

create or replace function public.nearby() returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); g uuid; rk text;
begin
  if c.id is null then raise exception 'No hero'; end if;
  update public.characters set seen_at = now() where id = c.id;
  select guild_id, rank into g, rk from public.guild_members where character_id = c.id;
  return jsonb_build_object(
    'here', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', o.id, 'name', o.name, 'level', o.level, 'class', o.class, 'subclass', o.subclass,
        'action', o.action, 'spot', o.city_spot,
        'guild', gg.tag, 'guild_name', gg.name, 'guild_id', gg.id, 'guild_color', gg.color,
        'party', public.party_of(o.id) is not null and public.party_size(public.party_of(o.id)) > 1,
        'same_party', coalesce(public.party_of(o.id) = public.party_of(c.id), false),
        'pvp_wins', o.pvp_wins, 'pvp_losses', o.pvp_losses
      ) order by o.level desc, o.name), '[]'::jsonb)
      from public.characters o
      left join public.guild_members gm on gm.character_id = o.id
      left join public.guilds gg on gg.id = gm.guild_id
      where o.location = c.location and o.id <> c.id and o.seen_at > now() - public.nearby_window()
        and coalesce(o.action, '') <> 'travel'),
    'guild_invites', (select coalesce(jsonb_agg(jsonb_build_object('guild_id', i.guild_id, 'name', gg.name, 'tag', gg.tag,
        'by', ch.name, 'at', i.created_at) order by i.created_at desc), '[]'::jsonb)
      from public.guild_invites i join public.guilds gg on gg.id = i.guild_id join public.characters ch on ch.id = i.invited_by
      where i.character_id = c.id and i.created_at > now() - interval '1 day'),
    'can_invite_guild', coalesce(rk in ('leader', 'officer'), false),
    'challenges', public.pvp_pending_json(c.id),
    'recent', (select coalesce(jsonb_agg(public.pvp_json(p) order by p.id desc), '[]'::jsonb) from (
        select * from public.pvp_fights p where (c.id = any(p.side_a) or c.id = any(p.side_b)) and p.status = 'done'
         order by p.id desc limit 5) p)
  );
end $$;

-- ---------------------------------------------------------------------------
-- Guild invites (officers invite; the hero accepts from anywhere)
-- ---------------------------------------------------------------------------
create table if not exists public.guild_invites (
  guild_id     uuid not null references public.guilds(id) on delete cascade,
  character_id uuid not null references public.characters(id) on delete cascade,
  invited_by   uuid not null references public.characters(id) on delete cascade,
  created_at   timestamptz not null default now(),
  primary key (guild_id, character_id)
);
alter table public.guild_invites enable row level security;

create or replace function public.guild_invite(p_char uuid) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); t public.characters; me text;
begin
  select * into t from public.characters where id = p_char;
  if t.id is null then raise exception 'No such hero'; end if;
  if exists (select 1 from public.guild_members where character_id = t.id) then raise exception '% is already in a guild', t.name; end if;
  if (select count(*) from public.guild_members where guild_id = m.guild_id) >= public.guild_max_members() then
    raise exception 'Your guild is full';
  end if;
  insert into public.guild_invites (guild_id, character_id, invited_by) values (m.guild_id, t.id, m.character_id)
  on conflict (guild_id, character_id) do update set created_at = now(), invited_by = excluded.invited_by;
  select name into me from public.characters where id = m.character_id;
  perform public.write_log(t.id, 'info', format('%s invites you to join %s. Answer under "Heroes here" on the Adventure tab.',
    me, (select name from public.guilds where id = m.guild_id)));
  perform public.guild_note(m.guild_id, format('%s invited %s to the guild.', me, t.name));
end $$;

create or replace function public.guild_invite_answer(p_guild uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if not exists (select 1 from public.guild_invites where guild_id = p_guild and character_id = c.id
                  and created_at > now() - interval '1 day') then
    delete from public.guild_invites where guild_id = p_guild and character_id = c.id;
    raise exception 'That invite has expired';
  end if;
  if p_accept then
    if exists (select 1 from public.guild_members where character_id = c.id) then raise exception 'Leave your guild first'; end if;
    perform public.guild_join_now(c.id, p_guild);
    delete from public.guild_invites where character_id = c.id;
  else
    delete from public.guild_invites where guild_id = p_guild and character_id = c.id;
    perform public.guild_note(p_guild, format('%s turned down the invite.', c.name));
  end if;
end $$;

-- Party invites by id (the existing party_invite takes a name; names are unique, so reuse it).
create or replace function public.party_invite_id(p_char uuid) returns bigint
language sql security definer set search_path = public as $$
  select public.party_invite((select name from public.characters where id = p_char))
$$;

-- ---------------------------------------------------------------------------
-- PvP
-- ---------------------------------------------------------------------------
create table if not exists public.pvp_fights (
  id          bigint generated always as identity primary key,
  location    text not null,
  challenger  uuid not null references public.characters(id) on delete cascade,
  target      uuid not null references public.characters(id) on delete cascade,
  side_a      uuid[] not null,
  side_b      uuid[] not null,
  kind        text not null,
  stake       int not null default 0,
  status      text not null default 'pending' check (status in ('pending', 'done', 'declined', 'cancelled', 'expired')),
  winner      text check (winner in ('a', 'b', 'draw')),
  rounds      int,
  log         jsonb not null default '[]',
  result      jsonb,
  created_at  timestamptz not null default now(),
  ended_at    timestamptz
);
create index if not exists pvp_fights_target on public.pvp_fights (target, status);
create index if not exists pvp_fights_challenger on public.pvp_fights (challenger, status);
alter table public.pvp_fights enable row level security;

create or replace function public.pvp_ttl() returns interval language sql immutable as $$ select interval '3 minutes' $$;
create or replace function public.pvp_max_rounds() returns int language sql immutable as $$ select 40 $$;

-- Heroes of cid's side who are here and free: cid plus party members in the same place.
create or replace function public.pvp_side(cid uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select array_agg(o.id order by o.id = cid desc, o.name)
    from public.characters o, public.characters c
   where c.id = cid and o.location = c.location
     and (o.id = cid or (public.party_of(cid) is not null and public.party_of(o.id) = public.party_of(cid)))
     and o.action is null
$$;

create or replace function public.pvp_names(ids uuid[]) returns text
language sql stable security definer set search_path = public as $$
  select string_agg(name, ', ' order by array_position(ids, id)) from public.characters where id = any(ids)
$$;

create or replace function public.pvp_kind(a uuid[], b uuid[]) returns text language sql immutable as $$
  select case when cardinality(a) = 1 and cardinality(b) = 1 then '1v1'
              when cardinality(a) = 1 or cardinality(b) = 1 then 'party_v_one'
              else 'party_v_party' end
$$;

create or replace function public.pvp_json(p public.pvp_fights) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', p.id, 'kind', p.kind, 'stake', p.stake, 'status', p.status, 'winner', p.winner,
    'rounds', p.rounds, 'created_at', p.created_at, 'ended_at', p.ended_at,
    'challenger', (select name from public.characters where id = p.challenger),
    'target', (select name from public.characters where id = p.target),
    'side_a', public.pvp_names(p.side_a), 'side_b', public.pvp_names(p.side_b),
    'log', p.log, 'result', p.result,
    'expires_at', p.created_at + public.pvp_ttl())
$$;

create or replace function public.pvp_pending_json(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(public.pvp_json(p) || jsonb_build_object('mine', p.challenger = cid) order by p.id desc), '[]'::jsonb)
    from public.pvp_fights p
   where p.status = 'pending' and p.created_at > now() - public.pvp_ttl()
     and (p.challenger = cid or p.target = cid)
$$;

create or replace function public.pvp_challenge(p_target uuid, p_stake int default 0) returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); t public.characters; a uuid[]; b uuid[]; new_id bigint;
  st int := greatest(0, coalesce(p_stake, 0));
begin
  if c.id is null then raise exception 'No hero'; end if;
  select * into t from public.characters where id = p_target;
  if t.id is null then raise exception 'No such hero'; end if;
  if t.id = c.id then raise exception 'You cannot challenge yourself'; end if;
  if t.location is distinct from c.location then raise exception '% is not here', t.name; end if;
  if c.action is not null then raise exception 'Finish what you are doing first'; end if;
  if t.action is not null then raise exception '% is busy', t.name; end if;
  if public.party_of(c.id) is not null and public.party_of(c.id) = public.party_of(t.id) then
    raise exception '% is in your party', t.name;
  end if;
  if st > 1000000 then raise exception 'The stake can be at most 1,000,000 gold'; end if;
  update public.pvp_fights set status = 'expired' where status = 'pending' and created_at <= now() - public.pvp_ttl();
  if exists (select 1 from public.pvp_fights where status = 'pending' and challenger = c.id) then
    raise exception 'You already have a challenge waiting. Cancel it first';
  end if;
  a := public.pvp_side(c.id); b := public.pvp_side(t.id);
  if st > 0 and exists (select 1 from public.characters where id = any(a) and gold < st) then
    raise exception 'Everyone on your side needs % gold for that stake', st;
  end if;
  insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake)
    values (c.location, c.id, t.id, a, b, public.pvp_kind(a, b), st) returning pvp_fights.id into new_id;
  perform public.write_log(t.id, 'info', format('%s challenges %s to a fight%s! Answer under "Heroes here" within 3 minutes.',
    public.pvp_names(a), case when cardinality(b) > 1 then 'your party' else 'you' end,
    case when st > 0 then format(' for %s gold each', st) else '' end));
  return new_id;
end $$;

create or replace function public.pvp_cancel(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  update public.pvp_fights set status = 'cancelled', ended_at = now()
   where id = p_id and status = 'pending' and challenger = c.id;
end $$;

create or replace function public.pvp_decline(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); p public.pvp_fights;
begin
  update public.pvp_fights set status = 'declined', ended_at = now()
   where id = p_id and status = 'pending' and target = c.id returning * into p;
  if p.id is not null then
    perform public.write_log(p.challenger, 'info', format('%s turned down your challenge.', c.name));
  end if;
end $$;

-- The fight itself. Fighters: one jsonb per hero with live stats and HP.
create or replace function public.pvp_fighter(cid uuid, side text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; s record; magic boolean; hp int;
begin
  select * into c from public.characters where id = cid;
  select * into s from public.char_stats(cid);
  hp := public.current_hp(cid);
  magic := coalesce(c.class, '') = 'arcanist' or (s.intellect > s.str and s.intellect > s.agi);
  return jsonb_build_object('id', cid, 'name', c.name, 'side', side, 'hp', greatest(1, hp), 'max', s.max_hp,
    'atk', round(s.atk * case when magic then 1 + 0.015 * s.intellect else 1 end, 2),
    'type', case when magic then 'arcane' else 'physical' end,
    'crit', least(0.6, s.crit), 'dodge', least(0.5, s.dodge), 'speed', least(4, greatest(0.5, s.speed)),
    'double', least(0.5, s.double), 'steal', least(0.5, coalesce(s.gear_lifesteal, 0)), 'res', s.res);
end $$;

create or replace function public.pvp_accept(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); p public.pvp_fights; f jsonb[] := '{}'; x jsonb; i int; j int;
  rnd int := 0; lg jsonb := '[]'; tgt int; alive_a int; alive_b int; hits int; dmg numeric; res numeric;
  n int; cand int[]; win text; pot bigint; winners uuid[]; losers uuid[]; share bigint; ln text;
  a uuid[]; b uuid[];
begin
  select * into p from public.pvp_fights where id = p_id for update;
  if p.id is null or p.target <> c.id then raise exception 'That challenge is not for you'; end if;
  if p.status <> 'pending' then raise exception 'That challenge is over'; end if;
  if p.created_at <= now() - public.pvp_ttl() then
    update public.pvp_fights set status = 'expired' where id = p.id;
    raise exception 'That challenge has expired';
  end if;
  -- Sides are taken again now: whoever of each party is still here and free fights.
  a := (select array_agg(x2) from unnest(p.side_a) x2 join public.characters o on o.id = x2
         where o.location = p.location and o.action is null);
  b := public.pvp_side(c.id);
  if a is null or not (p.challenger = any(a)) then
    update public.pvp_fights set status = 'cancelled', ended_at = now() where id = p.id;
    raise exception 'The challenger is no longer here';
  end if;
  if b is null or not (c.id = any(b)) then raise exception 'Finish what you are doing first'; end if;
  if p.stake > 0 and exists (select 1 from public.characters where (id = any(a) or id = any(b)) and gold < p.stake) then
    raise exception 'Someone in the fight no longer has % gold for the stake', p.stake;
  end if;
  if p.stake > 0 then
    update public.characters set gold = gold - p.stake where id = any(a) or id = any(b);
  end if;

  foreach x in array (select array_agg(public.pvp_fighter(u, 'a')) from unnest(a) u) loop f := f || x; end loop;
  foreach x in array (select array_agg(public.pvp_fighter(u, 'b')) from unnest(b) u) loop f := f || x; end loop;
  n := cardinality(f);
  lg := lg || jsonb_build_array(format('%s face %s.', public.pvp_names(a), public.pvp_names(b)));

  loop
    rnd := rnd + 1;
    exit when rnd > public.pvp_max_rounds();
    for i in 1..n loop
      continue when (f[i]->>'hp')::numeric <= 0;
      hits := floor((f[i]->>'speed')::numeric)::int + case when random() < (f[i]->>'speed')::numeric % 1 then 1 else 0 end;
      if random() < (f[i]->>'double')::numeric then hits := hits + 1; end if;
      for j in 1..greatest(1, hits) loop
        cand := array(select k from generate_subscripts(f, 1) k
                       where f[k]->>'side' <> f[i]->>'side' and (f[k]->>'hp')::numeric > 0);
        exit when cardinality(cand) = 0;
        tgt := cand[1 + floor(random() * cardinality(cand))::int];
        if random() < (f[tgt]->>'dodge')::numeric then
          ln := format('%s dodges %s.', f[tgt]->>'name', f[i]->>'name');
        else
          res := least(0.75, coalesce((f[tgt]->'res'->>(f[i]->>'type'))::numeric, 0));
          dmg := (f[i]->>'atk')::numeric * (0.85 + random() * 0.3) * (1 - res);
          if random() < (f[i]->>'crit')::numeric then dmg := dmg * 1.75; ln := ' Critical!'; else ln := ''; end if;
          dmg := greatest(1, round(dmg));
          f[tgt] := jsonb_set(f[tgt], '{hp}', to_jsonb(greatest(0, (f[tgt]->>'hp')::numeric - dmg)));
          if (f[i]->>'steal')::numeric > 0 then
            f[i] := jsonb_set(f[i], '{hp}', to_jsonb(least((f[i]->>'max')::numeric,
                      (f[i]->>'hp')::numeric + round(dmg * (f[i]->>'steal')::numeric))));
          end if;
          ln := format('%s hits %s for %s.%s', f[i]->>'name', f[tgt]->>'name', dmg, ln);
          if (f[tgt]->>'hp')::numeric <= 0 then ln := ln || format(' %s falls.', f[tgt]->>'name'); end if;
        end if;
        if jsonb_array_length(lg) < 160 then lg := lg || jsonb_build_array(format('R%s: %s', rnd, ln)); end if;
      end loop;
    end loop;
    select count(*) filter (where e->>'side' = 'a' and (e->>'hp')::numeric > 0),
           count(*) filter (where e->>'side' = 'b' and (e->>'hp')::numeric > 0)
      into alive_a, alive_b from unnest(f) e;
    exit when alive_a = 0 or alive_b = 0;
  end loop;

  if alive_b = 0 and alive_a > 0 then win := 'a';
  elsif alive_a = 0 and alive_b > 0 then win := 'b';
  else
    -- Time is up: the side with more of its HP left wins.
    select case when sa > sb + 0.001 then 'a' when sb > sa + 0.001 then 'b' else 'draw' end into win from (
      select coalesce(sum((e->>'hp')::numeric / (e->>'max')::numeric) filter (where e->>'side' = 'a'), 0) / cardinality(a) sa,
             coalesce(sum((e->>'hp')::numeric / (e->>'max')::numeric) filter (where e->>'side' = 'b'), 0) / cardinality(b) sb
        from unnest(f) e) q;
  end if;

  -- HP after the fight: what is left, at least 1.
  for i in 1..n loop
    update public.characters set hp = greatest(1, least((f[i]->>'max')::int, (f[i]->>'hp')::numeric::int)), hp_updated_at = now()
     where id = (f[i]->>'id')::uuid;
  end loop;

  pot := p.stake::bigint * (cardinality(a) + cardinality(b));
  if win = 'draw' then
    if p.stake > 0 then update public.characters set gold = gold + p.stake where id = any(a) or id = any(b); end if;
    lg := lg || jsonb_build_array('Neither side yields. A draw.');
  else
    winners := case win when 'a' then a else b end;
    losers := case win when 'a' then b else a end;
    update public.characters set pvp_wins = pvp_wins + 1 where id = any(winners);
    update public.characters set pvp_losses = pvp_losses + 1 where id = any(losers);
    if pot > 0 then
      share := pot / cardinality(winners);
      update public.characters set gold = gold + share where id = any(winners);
    end if;
    lg := lg || jsonb_build_array(format('%s win%s!%s', public.pvp_names(winners),
      case when cardinality(winners) = 1 then 's' else '' end,
      case when pot > 0 then format(' They take %s gold.', pot) else '' end));
  end if;

  update public.pvp_fights set status = 'done', winner = win, rounds = least(rnd, public.pvp_max_rounds()), log = lg,
         side_a = a, side_b = b, kind = public.pvp_kind(a, b), ended_at = now(),
         result = (select jsonb_agg(jsonb_build_object('name', e->>'name', 'side', e->>'side', 'hp', e->'hp', 'max', e->'max')) from unnest(f) e)
   where id = p.id returning * into p;
  insert into public.adventure_log (character_id, kind, body)
    select u, 'info', format('PvP: %s vs %s. %s', public.pvp_names(a), public.pvp_names(b),
      case when win = 'draw' then 'A draw.'
           when (win = 'a' and u = any(a)) or (win = 'b' and u = any(b)) then 'You won!' else 'You lost.' end)
      from unnest(a || b) u;
  if p.kind <> '1v1' or p.stake >= 1000 then
    perform public.system_chat(format('%s defeated %s in a fight%s.',
      public.pvp_names(case win when 'b' then b else a end), public.pvp_names(case win when 'b' then a else b end),
      case when p.stake > 0 then format(' for %s gold', pot) else '' end)) where win <> 'draw';
  end if;
  return public.pvp_json(p);
end $$;

-- Read your own fight log (the challenger sees the result too).
create or replace function public.pvp_get(p_id bigint) returns jsonb
language sql stable security definer set search_path = public as $$
  select public.pvp_json(p) from public.pvp_fights p
   where p.id = p_id and ((select id from public.my_character()) = any(p.side_a || p.side_b)
                          or (select id from public.my_character()) in (p.challenger, p.target))
$$;

-- Grants
revoke execute on function public.pvp_fighter(uuid, text), public.pvp_side(uuid), public.pvp_names(uuid[]),
  public.pvp_json(public.pvp_fights), public.pvp_pending_json(uuid) from public, anon, authenticated;
grant execute on function public.nearby(), public.guild_invite(uuid), public.guild_invite_answer(uuid, boolean),
  public.party_invite_id(uuid), public.pvp_challenge(uuid, int), public.pvp_cancel(bigint), public.pvp_decline(bigint),
  public.pvp_accept(bigint), public.pvp_get(bigint) to authenticated;

select public.system_chat('You can now see other heroes in the same place, invite them to your party or guild, and challenge them (or their whole party) to a fight.');
