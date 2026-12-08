-- v0.4.5: sieges (part 2 of guilds and land conquest).
--
-- Arsen decided (2026-12-08): "Siege with a warning". A guild officer declares a siege on a land.
-- The land's holders get 12 hours of warning, then a 2 hour window opens. During the window members
-- of the attacking guild who stand in the land assault its garrison, and members of the defending guild
-- (when a guild holds it) repair it. If the garrison falls inside the window, the land and every place
-- in it belong to the attacking guild. If it stands when the window closes, the siege fails.
--
-- Guesses awaiting Arsen: declaring costs the declarer 1,000 gold; the guild needs 3 members; one siege
-- at a time per guild and per land; a land can't be besieged again for 24 h after a siege ends;
-- Hearthmoor Vale (the Watch, the Starting City) can't be besieged; one assault or repair per hero per
-- 60 s; garrison HP = 60 x the average HP of the land's monsters (40x when a guild holds it).
--
-- There is no scheduler: sieges move from warning to open to done whenever anyone reads or acts
-- (siege_tick() is called from every siege RPC).

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------

-- Who held each land in the lore, so it can go back to them if a guild that holds it disbands.
alter table public.regions
  add column ruler_kind  text,
  add column ruler_name  text,
  add column ruler_ref   text,
  add column ruler_note  text,
  add column ruler_color text;
update public.regions set ruler_kind = owner_kind, ruler_name = owner_name, ruler_ref = owner_ref,
  ruler_note = owner_note, ruler_color = owner_color;
-- Every open land but the Vale can be besieged.
update public.regions set contestable = (open and id <> 'hearthmoor_vale');

create table public.sieges (
  id            bigint generated always as identity primary key,
  region        text not null references public.regions(id),
  attacker      uuid references public.guilds(id) on delete set null,
  attacker_name text not null,
  attacker_tag  text not null,
  attacker_color text not null,
  defender_kind text not null,        -- regions.owner_kind when declared
  defender_ref  text,                 -- guild id when a guild held it
  defender_name text,
  declared_by   uuid references public.characters(id) on delete set null,
  declared_at   timestamptz not null default now(),
  starts_at     timestamptz not null,
  ends_at       timestamptz not null,
  garrison_max  bigint not null,
  garrison_hp   bigint not null,
  status        text not null default 'pending' check (status in ('pending', 'won', 'failed', 'cancelled')),
  resolved_at   timestamptz
);
create index sieges_region on public.sieges (region, id desc);
create unique index sieges_one_per_land on public.sieges (region) where status = 'pending';
create unique index sieges_one_per_guild on public.sieges (attacker) where status = 'pending';

create table public.siege_actions (
  siege_id     bigint not null references public.sieges(id) on delete cascade,
  character_id uuid not null references public.characters(id) on delete cascade,
  name         text not null,
  side         text not null check (side in ('attack', 'defend')),
  amount       bigint not null default 0,
  times        int not null default 0,
  last_at      timestamptz not null default now(),
  primary key (siege_id, character_id)
);

alter table public.sieges        enable row level security;
alter table public.siege_actions enable row level security;
create policy "sieges are public" on public.sieges        for select to authenticated using (true);
create policy "sieges are public" on public.siege_actions for select to authenticated using (true);
grant select on public.sieges, public.siege_actions to authenticated;

-- ---------------------------------------------------------------------------
-- Rules
-- ---------------------------------------------------------------------------

create or replace function public.siege_cost()        returns int      language sql immutable as $$ select 1000 $$;
create or replace function public.siege_min_members() returns int      language sql immutable as $$ select 3 $$;
create or replace function public.siege_warning()     returns interval language sql immutable as $$ select interval '12 hours' $$;
create or replace function public.siege_window()      returns interval language sql immutable as $$ select interval '2 hours' $$;
create or replace function public.siege_truce()       returns interval language sql immutable as $$ select interval '24 hours' $$;
create or replace function public.siege_cooldown()    returns interval language sql immutable as $$ select interval '60 seconds' $$;

-- How tough a land's garrison is.
create or replace function public.siege_garrison(p_region text, p_guild_held boolean) returns bigint
language sql stable security definer set search_path = public as $$
  select greatest(5000, round(coalesce(avg(m.hp), 200) * case when p_guild_held then 40 else 60 end))::bigint
    from public.monsters m join public.zones z on z.id = m.zone_id
   where z.region = p_region and m.kind <> 'boss'
$$;

-- Hand a land to a guild (or back to its lore ruler when p_guild is null).
create or replace function public.land_set_owner(p_region text, p_guild uuid) returns void
language plpgsql security definer set search_path = public as $$
declare g public.guilds;
begin
  if p_guild is null then
    update public.regions set owner_kind = coalesce(ruler_kind, 'none'), owner_name = ruler_name, owner_ref = ruler_ref,
      owner_note = ruler_note, owner_color = coalesce(ruler_color, '#8a8174'), owner_since = now()
     where id = p_region;
  else
    select * into g from public.guilds where id = p_guild;
    update public.regions set owner_kind = 'guild', owner_name = g.name, owner_ref = g.id::text,
      owner_note = format('Taken by %s [%s] in a siege.', g.name, g.tag), owner_color = g.color, owner_since = now()
     where id = p_region;
  end if;
end $$;

-- Moves every siege whose time has come. Safe to call often.
create or replace function public.siege_tick() returns void
language plpgsql security definer set search_path = public as $$
declare s public.sieges; land text;
begin
  for s in select * from public.sieges where status = 'pending' and ends_at <= now() for update skip locked loop
    update public.sieges set status = 'failed', resolved_at = now() where id = s.id;
    select name into land from public.regions where id = s.region;
    perform public.system_chat(format('The siege of %s has failed. %s held.', land, coalesce(s.defender_name, 'The land')));
    if s.attacker is not null then
      perform public.guild_note(s.attacker, format('Our siege of %s failed. The garrison held.', land));
    end if;
    if s.defender_kind = 'guild' and s.defender_ref is not null and exists (select 1 from public.guilds where id = s.defender_ref::uuid) then
      perform public.guild_note(s.defender_ref::uuid, format('We held %s against %s.', land, s.attacker_name));
    end if;
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- Player actions
-- ---------------------------------------------------------------------------

create or replace function public.siege_declare(p_region text) returns bigint
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; c public.characters; g public.guilds; r public.regions; here text; sid bigint;
  last_end timestamptz; hp bigint;
begin
  perform public.siege_tick();
  m := public.guild_require('officer');
  select * into c from public.characters where id = m.character_id;
  select * into g from public.guilds where id = m.guild_id;
  select * into r from public.regions where id = p_region for update;
  if r.id is null then raise exception 'Unknown land'; end if;
  if not r.contestable then raise exception '% cannot be besieged', r.name; end if;
  if r.owner_kind = 'guild' and r.owner_ref = g.id::text then raise exception 'Your guild already holds %', r.name; end if;
  select z.region into here from public.zones z where z.id = c.location;
  if here is distinct from r.id then raise exception 'You must be in % to declare a siege on it', r.name; end if;
  if c.level < r.min_level then raise exception 'You need level % to lead a siege here', r.min_level; end if;
  if (select count(*) from public.guild_members where guild_id = g.id) < public.siege_min_members() then
    raise exception 'A guild needs at least % members to lay a siege', public.siege_min_members();
  end if;
  if exists (select 1 from public.sieges where attacker = g.id and status = 'pending') then
    raise exception 'Your guild is already besieging a land';
  end if;
  if exists (select 1 from public.sieges where region = r.id and status = 'pending') then
    raise exception 'Another siege of % is already under way', r.name;
  end if;
  select max(coalesce(resolved_at, ends_at)) into last_end from public.sieges where region = r.id and status <> 'cancelled';
  if last_end is not null and last_end + public.siege_truce() > now() then
    raise exception '% is under truce after its last siege, until %', r.name, to_char(last_end + public.siege_truce(), 'DD Mon HH24:MI "UTC"');
  end if;
  if c.gold < public.siege_cost() then raise exception 'Declaring a siege costs % gold', public.siege_cost(); end if;
  update public.characters set gold = gold - public.siege_cost() where id = c.id;
  hp := public.siege_garrison(r.id, r.owner_kind = 'guild');
  insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref,
                             defender_name, declared_by, starts_at, ends_at, garrison_max, garrison_hp)
  values (r.id, g.id, g.name, g.tag, g.color, r.owner_kind, r.owner_ref, r.owner_name, c.id,
          now() + public.siege_warning(), now() + public.siege_warning() + public.siege_window(), hp, hp)
  returning id into sid;
  perform public.write_log(c.id, 'info', format('You declared a siege on %s for %s gold.', r.name, public.siege_cost()));
  perform public.guild_note(g.id, format('%s declared a siege on %s. The assault opens in 12 hours and lasts 2.', c.name, r.name));
  perform public.system_chat(format('%s [%s] has declared a siege on %s, held by %s. The assault opens in 12 hours.',
    g.name, g.tag, r.name, coalesce(r.owner_name, 'no one')));
  if r.owner_kind = 'guild' and exists (select 1 from public.guilds where id = r.owner_ref::uuid) then
    perform public.guild_note(r.owner_ref::uuid, format('%s [%s] has declared a siege on our land %s! Be there when the assault opens.', g.name, g.tag, r.name));
  end if;
  return sid;
end $$;

-- Assault (attacking guild) or repair (defending guild) the garrison of the land you stand in.
create or replace function public.siege_strike() returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.guild_members; s public.sieges; here text; st record; side text;
  amt bigint; crit boolean := false; taken int := 0; my_hp int; lvl int; last timestamptz; land text; won boolean := false;
begin
  perform public.siege_tick();
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select z.region into here from public.zones z where z.id = c.location;
  select * into s from public.sieges where region = here and status = 'pending' for update;
  if s.id is null then raise exception 'There is no siege in this land'; end if;
  if now() < s.starts_at then raise exception 'The assault has not opened yet'; end if;
  select * into m from public.guild_members where character_id = c.id;
  if m.guild_id is not null and m.guild_id = s.attacker then side := 'attack';
  elsif m.guild_id is not null and s.defender_kind = 'guild' and m.guild_id::text = s.defender_ref then side := 'defend';
  else raise exception 'Only the besieging guild%s can take part', case when s.defender_kind = 'guild' then ' and the defenders' else '' end;
  end if;
  if c.action is not null or c.auto_monster is not null then raise exception 'You are busy'; end if;
  if exists (select 1 from public.battles b where b.character_id = c.id and b.ended_at is null) then raise exception 'Finish your fight first'; end if;
  select last_at into last from public.siege_actions where siege_id = s.id and character_id = c.id;
  if last is not null and now() - last < public.siege_cooldown() then
    raise exception 'Catch your breath (% s)', ceil(extract(epoch from public.siege_cooldown() - (now() - last)));
  end if;
  my_hp := public.current_hp(c.id);
  if my_hp < 1 then raise exception 'You are too wounded. Rest a moment'; end if;

  select * into st from public.char_stats(c.id);
  amt := greatest(1, round((st.atk + st.intellect) * 3 * (0.85 + random() * 0.3)))::bigint;
  if side = 'attack' then
    crit := random() < st.crit;
    if crit then amt := amt * 2; end if;
    amt := least(amt, s.garrison_hp);
    -- The walls strike back.
    select coalesce(max(z.min_level), 1) into lvl from public.zones z where z.region = s.region;
    if random() >= st.dodge then
      taken := greatest(1, round(lvl * 3 * (1 - coalesce((st.res->>'physical')::numeric, 0)) * (0.85 + random() * 0.3)))::int;
      taken := least(taken, my_hp - 1);
    end if;
    perform public.set_hp(c.id, my_hp - taken);
    update public.sieges set garrison_hp = garrison_hp - amt where id = s.id;
  else
    amt := round(amt * 0.75)::bigint;
    amt := least(amt, s.garrison_max - s.garrison_hp);
    update public.sieges set garrison_hp = garrison_hp + amt where id = s.id;
  end if;
  insert into public.siege_actions (siege_id, character_id, name, side, amount, times, last_at)
  values (s.id, c.id, c.name, side, amt, 1, now())
  on conflict (siege_id, character_id) do update
    set amount = siege_actions.amount + excluded.amount, times = siege_actions.times + 1, last_at = now();

  if side = 'attack' and s.garrison_hp - amt <= 0 then
    won := true;
    select name into land from public.regions where id = s.region;
    update public.sieges set status = 'won', resolved_at = now(), garrison_hp = 0 where id = s.id;
    perform public.land_set_owner(s.region, s.attacker);
    perform public.system_chat(format('%s [%s] has taken %s! %s broke the last of the garrison.', s.attacker_name, s.attacker_tag, land, c.name));
    perform public.guild_note(s.attacker, format('%s is ours! %s struck the final blow.', land, c.name));
    if s.defender_kind = 'guild' and exists (select 1 from public.guilds where id = s.defender_ref::uuid) then
      perform public.guild_note(s.defender_ref::uuid, format('We lost %s to %s.', land, s.attacker_name));
    end if;
    insert into public.adventure_log (character_id, kind, body)
      select gm.character_id, 'info', format('Your guild took %s in a siege.', land)
        from public.guild_members gm where gm.guild_id = s.attacker;
  end if;
  return jsonb_build_object('side', side, 'amount', amt, 'crit', crit, 'taken', taken, 'won', won);
end $$;

-- The declaring guild's leader or officers can call it off before the assault opens (no refund).
create or replace function public.siege_cancel() returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('officer'); s public.sieges; land text;
begin
  select * into s from public.sieges where attacker = m.guild_id and status = 'pending' for update;
  if s.id is null then raise exception 'Your guild is not besieging anything'; end if;
  if now() >= s.starts_at then raise exception 'The assault is under way. It is too late to call it off'; end if;
  update public.sieges set status = 'cancelled', resolved_at = now() where id = s.id;
  select name into land from public.regions where id = s.region;
  perform public.guild_note(m.guild_id, format('The siege of %s was called off.', land));
  perform public.system_chat(format('%s [%s] called off its siege of %s.', s.attacker_name, s.attacker_tag, land));
end $$;

-- Every siege that is under way, plus those that ended in the last day, with the top names on each side.
create or replace function public.siege_state() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; m public.guild_members;
begin
  perform public.siege_tick();
  c := public.my_character();
  select * into m from public.guild_members where character_id = c.id;
  return jsonb_build_object(
    'server_time', now(),
    'cost', public.siege_cost(), 'min_members', public.siege_min_members(),
    'warning_secs', extract(epoch from public.siege_warning())::int, 'window_secs', extract(epoch from public.siege_window())::int,
    'truce_secs', extract(epoch from public.siege_truce())::int, 'cooldown_secs', extract(epoch from public.siege_cooldown())::int,
    'my_guild', m.guild_id, 'my_rank', m.rank,
    'my_last', (select max(a.last_at) from public.siege_actions a join public.sieges s on s.id = a.siege_id
                 where a.character_id = c.id and s.status = 'pending'),
    'truces', (select coalesce(jsonb_object_agg(x.region, x.until), '{}'::jsonb) from (
                 select region, max(coalesce(resolved_at, ends_at)) + public.siege_truce() as until
                   from public.sieges where status <> 'cancelled' group by region
                 having max(coalesce(resolved_at, ends_at)) + public.siege_truce() > now()) x),
    'sieges', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', s.id, 'region', s.region, 'attacker', s.attacker, 'attacker_name', s.attacker_name, 'attacker_tag', s.attacker_tag,
        'attacker_color', s.attacker_color, 'defender_kind', s.defender_kind, 'defender_ref', s.defender_ref,
        'defender_name', s.defender_name, 'declared_at', s.declared_at, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
        'garrison_max', s.garrison_max, 'garrison_hp', s.garrison_hp, 'status', s.status, 'resolved_at', s.resolved_at,
        'attackers', (select coalesce(jsonb_agg(jsonb_build_object('name', a.name, 'amount', a.amount, 'times', a.times) order by a.amount desc), '[]'::jsonb)
                        from (select * from public.siege_actions where siege_id = s.id and side = 'attack' order by amount desc limit 10) a),
        'defenders', (select coalesce(jsonb_agg(jsonb_build_object('name', a.name, 'amount', a.amount, 'times', a.times) order by a.amount desc), '[]'::jsonb)
                        from (select * from public.siege_actions where siege_id = s.id and side = 'defend' order by amount desc limit 10) a)
      ) order by s.id desc), '[]'::jsonb)
      from public.sieges s where s.status = 'pending' or s.resolved_at > now() - interval '24 hours'));
end $$;

-- ---------------------------------------------------------------------------
-- A guild that disbands gives its lands back to their old rulers, and drops its siege.
-- ---------------------------------------------------------------------------

create or replace function public.guild_lands_on_delete() returns trigger
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  update public.sieges set status = 'cancelled', resolved_at = now() where attacker = old.id and status = 'pending';
  for r in select id, name, ruler_name from public.regions where owner_kind = 'guild' and owner_ref = old.id::text loop
    perform public.land_set_owner(r.id, null);
    perform public.system_chat(format('With %s gone, %s returns to %s.', old.name, r.name, coalesce(r.ruler_name, 'the wild')));
  end loop;
  return old;
end $$;
create trigger guild_lands_on_delete before delete on public.guilds
  for each row execute function public.guild_lands_on_delete();

-- A guild's new colour or name shows on its lands.
create or replace function public.guild_lands_on_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.regions set owner_color = new.color, owner_name = new.name
   where owner_kind = 'guild' and owner_ref = new.id::text;
  return new;
end $$;
create trigger guild_lands_on_update after update of color, name on public.guilds
  for each row execute function public.guild_lands_on_update();

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.siege_tick(), public.land_set_owner(text, uuid), public.siege_garrison(text, boolean),
  public.guild_lands_on_delete(), public.guild_lands_on_update()
  from public, anon, authenticated;
revoke execute on function public.siege_declare(text), public.siege_strike(), public.siege_cancel(), public.siege_state()
  from public, anon;
grant execute on function public.siege_declare(text), public.siege_strike(), public.siege_cancel(), public.siege_state()
  to authenticated;

do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.sieges;
  end if;
end $$;

select public.system_chat('Sieges have begun. A guild can now declare a siege on a land and try to take it from its ruler.');
