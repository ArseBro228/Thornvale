-- ---------------------------------------------------------------------------------------------------------------
-- 3. The Galleon: a ship that a guild builds and a guild sails. Rules in docs/DEVELOPMENT.md "The Galleon of a guild".
-- ---------------------------------------------------------------------------------------------------------------
-- guild_id: whose galleon it is; owner_id is then the member at its helm. When a guild disbands, whoever has the helm keeps the ship.
alter table public.ships add column if not exists guild_id uuid references public.guilds (id) on delete set null;
create unique index if not exists ships_guild on public.ships (guild_id) where guild_id is not null;
update public.ship_hulls set open = true where id = 'galleon' and not open;

-- The keel is laid with the money of the guild, by somebody the guild trusts.
create or replace function public.galleon_pay(p_gold bigint) returns public.guild_members language plpgsql security definer set search_path to 'public' as $$
declare m public.guild_members := public.guild_require('officer'); g public.guilds;
begin
  select * into g from public.guilds where id = m.guild_id for update;
  if exists (select 1 from public.ships where guild_id = g.id) then raise exception 'Your guild has a galleon already' using detail = public.err_ev('e_galleon_one', '[]'::jsonb); end if;
  if g.treasury < p_gold then
    raise exception 'A Galleon costs % gold from the treasury of the guild. There are %', p_gold, g.treasury using detail = public.err_ev('e_galleon_gold', jsonb_build_array(p_gold, g.treasury));
  end if;
  update public.guilds set treasury = treasury - p_gold where id = g.id;
  return m;
end $$;
select pg_temp.patch('public.ship_begin(text, text, text, jsonb)', 'r text; sid bigint; n text;', 'r text; sid bigint; n text; m public.guild_members;');
select pg_temp.patch('public.ship_begin(text, text, text, jsonb)', $a$if (select count(*) from public.ships where owner_id = c.id) >= public.ct('ship_max') then$a$,
  $b$if h.id <> 'galleon' and (select count(*) from public.ships where owner_id = c.id and guild_id is null) >= public.ct('ship_max') then$b$);
select pg_temp.patch('public.ship_begin(text, text, text, jsonb)', '  perform public.ship_pay(c, h.gold);', '  if h.id = ''galleon'' then m := public.galleon_pay(h.gold); else perform public.ship_pay(c, h.gold); end if;');
select pg_temp.patch('public.ship_begin(text, text, text, jsonb)', $a$state, city, need) values (c.id, n, h.id, p_build, parts, 'building', c.location, need) returning id into sid;$a$,
  $b$state, city, need, guild_id) values (c.id, n, h.id, p_build, parts, 'building', c.location, need, m.guild_id) returning id into sid;
  if m.guild_id is not null then
    perform public.guild_note(m.guild_id, format('%s lays the keel of our galleon in %s. Her name is %s. Everybody can bring materials to the shipyard there.', c.name, (select name from public.zones where id = c.location), n));
  end if;$b$);
select pg_temp.patch('public.ship_give(bigint, jsonb)', $a$  if c.id <> s.owner_id then perform$a$, $b$  if s.guild_id is not null then
    perform public.guild_note(s.guild_id, format('%s brings %s units of materials for %s.', c.name, moved, s.name));
    if left_n = '{}'::jsonb then perform public.guild_note(s.guild_id, format('Every piece of %s is there. The shipwrights roll up their sleeves.', s.name)); end if;
  end if;
  if c.id <> s.owner_id then perform$b$);

-- Aboard a galleon there is the guild and nobody else, whatever the captain thinks of them.
create or replace function public.ship_friend(s public.ships, cid uuid) returns boolean language sql stable security definer set search_path to 'public' as $$
  select case when s.guild_id is not null then s.owner_id = cid or coalesce(public.guild_of(cid) = s.guild_id, false) else
    s.owner_id = cid
      or (not public.blocked_between(s.owner_id, cid)
          and (s.open_to = 'all'
               or (s.open_to = 'friends' and (exists (select 1 from public.friends f where f.owner = s.owner_id and f.friend = cid)
                    or coalesce(public.party_of(cid) = public.party_of(s.owner_id), false)
                    or coalesce(public.guild_of(cid) = public.guild_of(s.owner_id), false))))) end
$$;

-- Who may take the helm: an officer or the leader who can reach the ship, or from anywhere when the captain is not aboard.
create or replace function public.galleon_helm_ok(s public.ships, c public.characters) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
begin
  return s.guild_id is not null and s.owner_id <> c.id and s.state <> 'battle'
     and exists (select 1 from public.guild_members m where m.character_id = c.id and m.guild_id = s.guild_id and m.rank in ('leader', 'officer'))
     and (public.ship_in_reach(s, c) or not exists (select 1 from public.ship_aboard a where a.ship_id = s.id and a.character_id = s.owner_id));
end $$;
create or replace function public.ship_helm(p_ship bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_settle(p_ship);
begin
  if s.id is null or not public.galleon_helm_ok(s, c) then raise exception 'You cannot take the helm of this ship now' using detail = public.err_ev('e_galleon_helm', '[]'::jsonb); end if;
  update public.ships set owner_id = c.id where id = s.id;
  perform public.write_log(s.owner_id, 'info', format('%s takes the helm of %s.', c.name, s.name));
  perform public.guild_note(s.guild_id, format('%s takes the helm of %s.', c.name, s.name));
  perform public.sea_poke(s.id, null);
end $$;

-- What lies in the hold goes into the store of the guild. Every member may do that, in any port.
create or replace function public.ship_store(p_ship bigint) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships := public.ship_settle(p_ship); n bigint;
begin
  if s.id is null or s.guild_id is null or not public.ship_friend(s, c.id) then raise exception 'That is not your ship' using detail = public.err_ev('e_ship_not_yours', '[]'::jsonb); end if;
  if s.state <> 'docked' or not public.ship_in_reach(s, c) then raise exception '% does not lie in this harbour', s.name using detail = public.err_ev('e_ship_not_here', jsonb_build_array(s.name)); end if;
  select coalesce(sum(qty), 0) into n from public.ship_goods where ship_id = s.id;
  if n = 0 then raise exception 'The hold is empty' using detail = public.err_ev('e_galleon_empty', '[]'::jsonb); end if;
  perform public.guild_res_add(s.guild_id, g.resource_id, g.qty) from public.ship_goods g where g.ship_id = s.id;
  delete from public.ship_goods where ship_id = s.id;
  perform public.guild_note(s.guild_id, format('%s carries the cargo of %s into the store of the guild: %s units.', c.name, s.name, n));
  return json_build_object('moved', n);
end $$;

-- A galleon is broken up by the leader, and what is left of it belongs to the guild.
select pg_temp.patch('public.ship_break(bigint)', $a$  select * into h from public.ship_hulls where id = s.hull;$a$, $b$  if s.guild_id is not null then perform public.guild_require('leader'); end if;
  select * into h from public.ship_hulls where id = s.hull;$b$);
select pg_temp.patch('public.ship_break(bigint)', 'if n > 0 then perform public.res_add(c.id, r, n); end if;', 'if n > 0 and s.guild_id is not null then perform public.guild_res_add(s.guild_id, r, n); elsif n > 0 then perform public.res_add(c.id, r, n); end if;');
select pg_temp.patch('public.ship_break(bigint)', $a$  if early then update public.characters set$a$, $b$  if early and s.guild_id is not null then update public.guilds set treasury = treasury + h.gold / 2 where id = s.guild_id;
  elsif early then update public.characters set$b$);
select pg_temp.patch('public.ship_break(bigint)', $a$  delete from public.ships where id = s.id;$a$, $b$  if s.guild_id is not null then perform public.guild_note(s.guild_id, format('%s has had %s broken up. The materials are in the store.', c.name, s.name)); end if;
  delete from public.ships where id = s.id;$b$);
-- A pilot may also bring a galleon whose crew has been away for a day; the fishermen look after them.
select pg_temp.patch('public.ship_fetch(bigint)', 'exists (select 1 from public.ship_aboard where ship_id = s.id) then',
  'exists (select 1 from public.ship_aboard a join public.characters o on o.id = a.character_id where a.ship_id = s.id and (s.guild_id is null or o.seen_at > now() - interval ''1 day'')) then');

-- Who leaves the guild leaves the helm, and the deck too if the ship lies in a harbour.
create or replace function public.galleon_heir(p_guild uuid, p_not uuid) returns uuid language plpgsql stable security definer set search_path to 'public' as $$
begin
  return (select m.character_id from public.guild_members m where m.guild_id = p_guild and m.character_id <> p_not order by m.rank = 'leader' desc, m.rank = 'officer' desc, m.joined_at limit 1);
end $$;
create or replace function public.galleon_on_leave() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  update public.ships set owner_id = coalesce(public.galleon_heir(old.guild_id, old.character_id), owner_id) where guild_id = old.guild_id and owner_id = old.character_id;
  delete from public.ship_aboard a using public.ships s where a.character_id = old.character_id and s.id = a.ship_id and s.guild_id = old.guild_id and s.state = 'docked' and s.owner_id <> old.character_id;
  return old;
end $$;
drop trigger if exists galleon_on_leave on public.guild_members;
create trigger galleon_on_leave after delete on public.guild_members for each row execute function public.galleon_on_leave();
-- A hero who is deleted does not take the ship of the guild along.
create or replace function public.galleon_on_death() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  update public.ships set owner_id = coalesce(public.galleon_heir(guild_id, old.id), owner_id) where owner_id = old.id and guild_id is not null;
  return old;
end $$;
drop trigger if exists galleon_on_death on public.characters;
create trigger galleon_on_death before delete on public.characters for each row execute function public.galleon_on_death();

select pg_temp.patch('public.ship_json(public.ships, public.characters)', $a$'mood', s.mood, 'open_to', s.open_to, 'reach', reach,$a$, $b$'mood', s.mood, 'open_to', s.open_to, 'reach', reach,
    'guild', (select jsonb_build_object('name', g.name, 'tag', g.tag) from public.guilds g where g.id = s.guild_id), 'helm', public.galleon_helm_ok(s, c),$b$);
select pg_temp.patch('public.ship_state()', $a$    'here', coalesce(($a$, $b$    -- The galleon of the hero's guild, wherever it is.
    'galleon', (select public.ship_json(s, c) from public.ships s where s.guild_id = public.guild_of(c.id) and s.owner_id <> c.id and s.id is distinct from on_ship.id),
    'here', coalesce(($b$);
insert into public.play_rules (fn, kind) values ('ship_helm', 'act'), ('ship_store', 'act') on conflict (fn) do nothing;
revoke all on function public.ship_helm(bigint), public.ship_store(bigint) from public, anon;
grant execute on function public.ship_helm(bigint), public.ship_store(bigint) to authenticated;
