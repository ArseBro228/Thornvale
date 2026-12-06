-- Thornvale stage 1 schema.
-- Run this once in Supabase -> SQL Editor (or with `supabase db push`).
--
-- Design rule: the browser never writes game tables directly. Every action
-- goes through a SECURITY DEFINER function below, which checks the rules
-- on the server, so players cannot cheat by editing requests.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Static content (zones, monsters, items). Edit these rows to rebalance.
-- ---------------------------------------------------------------------------

create table public.zones (
  id            text primary key,
  name          text not null,
  description   text not null,
  min_level     int  not null,
  hunt_seconds  int  not null,
  sort          int  not null
);

create table public.monsters (
  id        text primary key,
  zone_id   text not null references public.zones(id),
  name      text not null,
  level     int  not null,
  hp        int  not null,
  atk       int  not null
);

create table public.item_templates (
  id         text primary key,
  name       text not null,
  slot       text not null check (slot in ('weapon','armor','trinket')),
  rarity     text not null check (rarity in ('common','uncommon','rare','epic')),
  min_level  int  not null default 1,
  atk        int  not null default 0,
  def        int  not null default 0,
  str        int  not null default 0,
  agi        int  not null default 0,
  intellect  int  not null default 0,
  vit        int  not null default 0,
  value      int  not null default 1,
  flavor     text
);

create table public.zone_loot (
  zone_id  text not null references public.zones(id),
  item_id  text not null references public.item_templates(id),
  chance   numeric not null check (chance > 0 and chance <= 1),
  primary key (zone_id, item_id)
);

-- ---------------------------------------------------------------------------
-- Player data
-- ---------------------------------------------------------------------------

create table public.characters (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null unique references auth.users(id) on delete cascade,
  name            text not null check (name ~ '^[A-Za-z][A-Za-z0-9_]{2,15}$'),
  class           text not null check (class in ('warden','arcanist','ranger')),
  level           int  not null default 1,
  xp              int  not null default 0,
  gold            int  not null default 10,
  str             int  not null,
  agi             int  not null,
  intellect       int  not null,
  vit             int  not null,
  stat_points     int  not null default 0,
  hp              int  not null,
  hp_updated_at   timestamptz not null default now(),
  action          text check (action in ('hunt')),
  action_zone     text references public.zones(id),
  action_ends_at  timestamptz,
  last_boss_hit   timestamptz,
  last_chat_at    timestamptz,
  kills           int  not null default 0,
  created_at      timestamptz not null default now()
);
create unique index characters_name_lower on public.characters (lower(name));

create table public.inventory (
  id            bigint generated always as identity primary key,
  character_id  uuid not null references public.characters(id) on delete cascade,
  item_id       text not null references public.item_templates(id),
  equipped      boolean not null default false,
  acquired_at   timestamptz not null default now()
);
create index inventory_character on public.inventory (character_id);

create table public.adventure_log (
  id            bigint generated always as identity primary key,
  character_id  uuid not null references public.characters(id) on delete cascade,
  kind          text not null,
  body          text not null,
  created_at    timestamptz not null default now()
);
create index adventure_log_character on public.adventure_log (character_id, id desc);

create table public.chat_messages (
  id            bigint generated always as identity primary key,
  character_id  uuid references public.characters(id) on delete set null,
  author        text not null,
  kind          text not null default 'player' check (kind in ('player','system')),
  body          text not null check (char_length(body) between 1 and 280),
  created_at    timestamptz not null default now()
);

create table public.world_boss (
  id          int primary key default 1 check (id = 1),
  name        text not null,
  level       int  not null,
  hp          bigint not null,
  max_hp      bigint not null,
  generation  int  not null default 1,
  spawned_at  timestamptz not null default now()
);

create table public.boss_damage (
  generation    int  not null,
  character_id  uuid not null references public.characters(id) on delete cascade,
  name          text not null,
  damage        bigint not null default 0,
  hits          int not null default 0,
  primary key (generation, character_id)
);

-- ---------------------------------------------------------------------------
-- Row level security: read what you may see, write nothing directly.
-- ---------------------------------------------------------------------------

alter table public.zones          enable row level security;
alter table public.monsters       enable row level security;
alter table public.item_templates enable row level security;
alter table public.zone_loot      enable row level security;
alter table public.characters     enable row level security;
alter table public.inventory      enable row level security;
alter table public.adventure_log  enable row level security;
alter table public.chat_messages  enable row level security;
alter table public.world_boss     enable row level security;
alter table public.boss_damage    enable row level security;

create policy "content is public" on public.zones          for select using (true);
create policy "content is public" on public.monsters       for select using (true);
create policy "content is public" on public.item_templates for select using (true);
create policy "content is public" on public.zone_loot      for select using (true);
create policy "players see boss"  on public.world_boss     for select to authenticated using (true);
create policy "players see board" on public.boss_damage    for select to authenticated using (true);
create policy "players read chat" on public.chat_messages  for select to authenticated using (true);
create policy "players see heroes" on public.characters    for select to authenticated using (true);
create policy "own inventory" on public.inventory for select to authenticated
  using (character_id in (select id from public.characters where user_id = auth.uid()));
create policy "own log" on public.adventure_log for select to authenticated
  using (character_id in (select id from public.characters where user_id = auth.uid()));

-- ---------------------------------------------------------------------------
-- Helpers (not callable by players)
-- ---------------------------------------------------------------------------

create or replace function public.xp_to_next(lvl int) returns int
language sql immutable as $$ select 20 * lvl * lvl + 30 $$;

-- Derived combat stats from base stats + equipped gear + class.
create or replace function public.char_stats(cid uuid)
returns table (str int, agi int, intellect int, vit int, atk int, def int,
               max_hp int, crit numeric, dodge numeric)
language plpgsql stable security definer set search_path = public as $$
declare
  c public.characters;
  g record;
  primary_stat int;
begin
  select * into c from public.characters where id = cid;
  select coalesce(sum(t.atk),0) atk, coalesce(sum(t.def),0) def,
         coalesce(sum(t.str),0) str, coalesce(sum(t.agi),0) agi,
         coalesce(sum(t.intellect),0) intellect, coalesce(sum(t.vit),0) vit
    into g
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equipped;

  str := c.str + g.str; agi := c.agi + g.agi;
  intellect := c.intellect + g.intellect; vit := c.vit + g.vit;
  primary_stat := case c.class when 'warden' then str when 'arcanist' then intellect else agi end;

  atk := g.atk + primary_stat * 2 + c.level
         + case c.class when 'arcanist' then (intellect * 0.4)::int else 0 end;
  def := g.def + vit / 2 + case c.class when 'warden' then str / 3 else 0 end;
  max_hp := 40 + vit * 8 + c.level * 5 + case c.class when 'warden' then 20 else 0 end;
  crit := least(0.40, 0.03 + agi * 0.005 + case c.class when 'ranger' then 0.05 else 0 end);
  dodge := least(0.25, agi * 0.003);
  return next;
end $$;

-- HP regenerates fully over 2 minutes of real time.
create or replace function public.current_hp(cid uuid) returns int
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; m int;
begin
  select * into c from public.characters where id = cid;
  select max_hp into m from public.char_stats(cid);
  return least(m, c.hp + floor(extract(epoch from now() - c.hp_updated_at) * m / 120.0)::int);
end $$;

create or replace function public.set_hp(cid uuid, new_hp int) returns void
language sql security definer set search_path = public as $$
  update public.characters set hp = greatest(0, new_hp), hp_updated_at = now() where id = cid
$$;

create or replace function public.write_log(cid uuid, k text, b text) returns void
language sql security definer set search_path = public as $$
  insert into public.adventure_log (character_id, kind, body) values (cid, k, b);
  delete from public.adventure_log where character_id = cid and id not in
    (select id from public.adventure_log where character_id = cid order by id desc limit 50);
$$;

create or replace function public.give_xp(cid uuid, amount int) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; gained int := 0;
begin
  select * into c from public.characters where id = cid for update;
  c.xp := c.xp + amount;
  while c.level < 20 and c.xp >= public.xp_to_next(c.level) loop
    c.xp := c.xp - public.xp_to_next(c.level);
    c.level := c.level + 1;
    gained := gained + 1;
  end loop;
  if c.level >= 20 then c.xp := least(c.xp, public.xp_to_next(20)); end if;
  update public.characters
     set xp = c.xp, level = c.level, stat_points = stat_points + gained * 5
   where id = cid;
  if gained > 0 then
    update public.characters set hp = (select max_hp from public.char_stats(cid)), hp_updated_at = now()
     where id = cid;  -- full heal on level up
    perform public.write_log(cid, 'level', format('You reached level %s! +%s stat points.', c.level, gained * 5));
  end if;
  return gained;
end $$;

create or replace function public.my_character() returns public.characters
language sql stable security definer set search_path = public as $$
  select * from public.characters where user_id = auth.uid()
$$;

create or replace function public.system_chat(msg text) returns void
language sql security definer set search_path = public as $$
  insert into public.chat_messages (author, kind, body) values ('Thornvale', 'system', left(msg, 280));
  delete from public.chat_messages where id < (select max(id) - 500 from public.chat_messages);
$$;

-- ---------------------------------------------------------------------------
-- Player actions (RPC). Called from the browser via supabase.rpc(...)
-- ---------------------------------------------------------------------------

create or replace function public.create_character(p_name text, p_class text)
returns uuid language plpgsql security definer set search_path = public as $$
declare cid uuid; s int[]; starter text;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if exists (select 1 from public.characters where user_id = auth.uid()) then
    raise exception 'You already have a hero';
  end if;
  if p_name !~ '^[A-Za-z][A-Za-z0-9_]{2,15}$' then
    raise exception 'Name must be 3-16 letters, numbers or _ and start with a letter';
  end if;
  if exists (select 1 from public.characters where lower(name) = lower(p_name)) then
    raise exception 'That name is taken';
  end if;
  s := case p_class
         when 'warden'   then array[7,3,2,7]
         when 'arcanist' then array[2,4,8,4]
         when 'ranger'   then array[3,8,2,5]
       end;
  if s is null then raise exception 'Unknown class'; end if;
  starter := case p_class when 'warden' then 'rusty_sword'
                          when 'arcanist' then 'ash_wand' else 'hunting_bow' end;

  insert into public.characters (user_id, name, class, str, agi, intellect, vit, hp)
  values (auth.uid(), p_name, p_class, s[1], s[2], s[3], s[4], 1)
  returning id into cid;
  insert into public.inventory (character_id, item_id, equipped) values (cid, starter, true);
  update public.characters set hp = (select max_hp from public.char_stats(cid)) where id = cid;
  perform public.write_log(cid, 'info', 'You arrive in Thornvale. The thorns are growing again.');
  perform public.system_chat(format('%s has arrived in Thornvale.', p_name));
  return cid;
end $$;

create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; st record;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into st from public.char_stats(c.id);
  return json_build_object(
    'character', row_to_json(c),
    'stats', row_to_json(st),
    'hp', public.current_hp(c.id),
    'xp_to_next', public.xp_to_next(c.level),
    'server_time', now(),
    'inventory', coalesce((select json_agg(json_build_object(
        'id', i.id, 'equipped', i.equipped, 'item', row_to_json(t)) order by i.equipped desc, t.slot, i.id)
      from public.inventory i join public.item_templates t on t.id = i.item_id
      where i.character_id = c.id), '[]'::json),
    'log', coalesce((select json_agg(l order by l.id desc) from
      (select id, kind, body, created_at from public.adventure_log
        where character_id = c.id order by id desc limit 30) l), '[]'::json)
  );
end $$;

create or replace function public.equip_item(p_inventory_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.item_templates;
begin
  c := public.my_character();
  select it.* into t from public.inventory i join public.item_templates it on it.id = i.item_id
   where i.id = p_inventory_id and i.character_id = c.id;
  if t.id is null then raise exception 'Item not found'; end if;
  if t.min_level > c.level then raise exception 'You need level % for that', t.min_level; end if;
  if c.action is not null then raise exception 'Finish your hunt first'; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.inventory i set equipped = false
    from public.item_templates it
   where it.id = i.item_id and i.character_id = c.id and it.slot = t.slot;
  update public.inventory set equipped = true where id = p_inventory_id;
end $$;

create or replace function public.unequip_item(p_inventory_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.action is not null then raise exception 'Finish your hunt first'; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.inventory set equipped = false where id = p_inventory_id and character_id = c.id;
end $$;

create or replace function public.sell_item(p_inventory_id bigint)
returns int language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.item_templates;
begin
  c := public.my_character();
  select it.* into t from public.inventory i join public.item_templates it on it.id = i.item_id
   where i.id = p_inventory_id and i.character_id = c.id and not i.equipped;
  if t.id is null then raise exception 'Item not found (unequip it first)'; end if;
  delete from public.inventory where id = p_inventory_id;
  update public.characters set gold = gold + t.value where id = c.id;
  perform public.write_log(c.id, 'info', format('Sold %s for %s gold.', t.name, t.value));
  return t.value;
end $$;

create or replace function public.start_hunt(p_zone text)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; ends timestamptz;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.action is not null then raise exception 'You are already busy'; end if;
  select * into z from public.zones where id = p_zone;
  if z.id is null then raise exception 'Unknown zone'; end if;
  if c.level < z.min_level then raise exception 'You need level % to hunt there', z.min_level; end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;
  ends := now() + make_interval(secs => z.hunt_seconds);
  update public.characters set action = 'hunt', action_zone = z.id, action_ends_at = ends where id = c.id;
  return ends;
end $$;

-- Resolves a finished hunt: one fight against a random monster of the zone.
create or replace function public.finish_hunt()
returns json language plpgsql security definer set search_path = public as $$
declare
  c public.characters; st record; m public.monsters; z public.zones;
  hp int; mhp int; dmg int; rounds int := 0; crits int := 0;
  won boolean; xp_gain int; gold_gain int; loot public.item_templates;
  levels int; lines text[] := '{}';
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.action is distinct from 'hunt' then raise exception 'You are not hunting'; end if;
  if now() < c.action_ends_at then raise exception 'The hunt is not over yet'; end if;

  select * into z from public.zones where id = c.action_zone;
  select * into m from public.monsters where zone_id = z.id order by random() limit 1;
  select * into st from public.char_stats(c.id);
  hp := public.current_hp(c.id);
  mhp := m.hp;

  while hp > 0 and mhp > 0 and rounds < 30 loop
    rounds := rounds + 1;
    dmg := greatest(1, round(st.atk * (0.85 + random() * 0.3)))::int;
    if random() < st.crit then dmg := dmg * 2; crits := crits + 1; end if;
    mhp := mhp - dmg;
    exit when mhp <= 0;
    if random() >= st.dodge then
      hp := hp - greatest(1, round((m.atk - st.def / 2.0) * (0.85 + random() * 0.3)))::int;
    end if;
  end loop;

  won := mhp <= 0;
  update public.characters set action = null, action_zone = null, action_ends_at = null where id = c.id;

  if won then
    xp_gain := m.level * 8 + 4;
    gold_gain := m.level * 2 + floor(random() * (m.level * 2 + 3))::int;
    perform public.set_hp(c.id, hp);
    update public.characters set gold = gold + gold_gain, kills = kills + 1 where id = c.id;
    perform public.write_log(c.id, 'win', format('You defeated a %s (lv %s) in %s rounds%s. +%s XP, +%s gold.',
      m.name, m.level, rounds, case when crits > 0 then format(', %s critical hits', crits) else '' end,
      xp_gain, gold_gain));
    select t.* into loot from public.zone_loot zl join public.item_templates t on t.id = zl.item_id
     where zl.zone_id = z.id and random() < zl.chance order by random() limit 1;
    if loot.id is not null then
      insert into public.inventory (character_id, item_id) values (c.id, loot.id);
      perform public.write_log(c.id, 'loot', format('Loot: %s (%s).', loot.name, loot.rarity));
      if loot.rarity in ('rare','epic') then
        perform public.system_chat(format('%s found %s (%s) in %s!', c.name, loot.name, loot.rarity, z.name));
      end if;
    end if;
    levels := public.give_xp(c.id, xp_gain);
    if levels > 0 and (c.level + levels) / 5 > c.level / 5 then
      perform public.system_chat(format('%s reached level %s!', c.name, (c.level + levels) / 5 * 5));
    end if;
  else
    -- Death penalty (placeholder, see open design questions): lose 10% gold, wake at 0 HP.
    gold_gain := -(c.gold / 10);
    update public.characters set gold = gold + gold_gain where id = c.id;
    perform public.set_hp(c.id, 0);
    perform public.write_log(c.id, 'loss', format('A %s (lv %s) beat you. You crawl back to camp and drop %s gold.',
      m.name, m.level, -gold_gain));
  end if;

  return json_build_object('won', won, 'monster', m.name, 'rounds', rounds,
                           'xp', coalesce(xp_gain, 0), 'gold', gold_gain,
                           'loot', case when loot.id is null then null else row_to_json(loot) end);
end $$;

create or replace function public.cancel_hunt() returns void
language sql security definer set search_path = public as $$
  update public.characters set action = null, action_zone = null, action_ends_at = null
   where user_id = auth.uid()
$$;

create or replace function public.send_chat(p_body text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.characters; b text := btrim(p_body);
begin
  c := public.my_character();
  if c.id is null then raise exception 'Create a hero to chat'; end if;
  if b = '' or char_length(b) > 280 then raise exception 'Messages are 1-280 characters'; end if;
  if c.last_chat_at is not null and now() - c.last_chat_at < interval '2 seconds' then
    raise exception 'Slow down a little';
  end if;
  update public.characters set last_chat_at = now() where id = c.id;
  insert into public.chat_messages (character_id, author, body) values (c.id, c.name, b);
  delete from public.chat_messages where id < (select max(id) - 500 from public.chat_messages);
end $$;

-- Shared world boss. Everyone hits the same boss; it fights back a little.
create or replace function public.attack_boss()
returns json language plpgsql security definer set search_path = public as $$
declare
  c public.characters; st record; b public.world_boss; my_hp int;
  dmg int; crit boolean; taken int := 0; killed boolean := false;
  r record; share numeric; xp_r int; gold_r int; top uuid; drop_item text;
  cooldown constant interval := interval '30 seconds';
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.level < 3 then raise exception 'Reach level 3 before facing the Briar King'; end if;
  if c.last_boss_hit is not null and now() - c.last_boss_hit < cooldown then
    raise exception 'Catch your breath (% s)', ceil(extract(epoch from cooldown - (now() - c.last_boss_hit)));
  end if;
  my_hp := public.current_hp(c.id);
  if my_hp < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;

  select * into b from public.world_boss where id = 1 for update;
  select * into st from public.char_stats(c.id);
  dmg := greatest(1, round(st.atk * 3 * (0.85 + random() * 0.3)))::int;
  crit := random() < st.crit;
  if crit then dmg := dmg * 2; end if;
  dmg := least(dmg, b.hp)::int;

  if random() >= st.dodge then
    taken := greatest(1, round((b.level * 4 - st.def / 2.0) * (0.85 + random() * 0.3)))::int;
    taken := least(taken, my_hp - 1);  -- the boss wounds but never kills
  end if;
  perform public.set_hp(c.id, my_hp - taken);
  update public.characters set last_boss_hit = now() where id = c.id;

  insert into public.boss_damage (generation, character_id, name, damage, hits)
  values (b.generation, c.id, c.name, dmg, 1)
  on conflict (generation, character_id)
  do update set damage = boss_damage.damage + excluded.damage, hits = boss_damage.hits + 1;

  update public.world_boss w set hp = w.hp - dmg where w.id = 1;

  if b.hp - dmg <= 0 then
    killed := true;
    select character_id into top from public.boss_damage
     where generation = b.generation order by damage desc limit 1;
    for r in select * from public.boss_damage where generation = b.generation loop
      share := r.damage::numeric / b.max_hp;
      xp_r := 40 + round(share * 2000)::int;
      gold_r := 20 + round(share * 800)::int;
      update public.characters set gold = gold + gold_r where id = r.character_id;
      perform public.write_log(r.character_id, 'boss',
        format('The %s has fallen! Your share: %s XP, %s gold.', b.name, xp_r, gold_r));
      perform public.give_xp(r.character_id, xp_r);
      if r.character_id = top or random() < 0.25 then
        select id into drop_item from public.item_templates
         where id in ('briar_crown','kingsthorn_blade','heartwood_charm') order by random() limit 1;
        insert into public.inventory (character_id, item_id) values (r.character_id, drop_item);
        perform public.write_log(r.character_id, 'loot', 'Loot from the Briar King: '
          || (select name from public.item_templates where id = drop_item) || '!');
      end if;
    end loop;
    perform public.system_chat(format('%s landed the final blow on the %s! It will regrow stronger.', c.name, b.name));
    update public.world_boss w
       set generation = w.generation + 1,
           max_hp = round(w.max_hp * 1.15),
           hp = round(w.max_hp * 1.15),
           spawned_at = now()
     where w.id = 1;
  end if;

  return json_build_object('damage', dmg, 'crit', crit, 'taken', taken, 'killed', killed);
end $$;

-- allocate_stat only touches the four stats.
create or replace function public.allocate_stat(p_stat text, p_amount int)
returns void language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  if p_stat not in ('str','agi','intellect','vit') then raise exception 'Unknown stat'; end if;
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if p_amount < 1 or p_amount > c.stat_points then raise exception 'Not enough stat points'; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  execute format('update public.characters set %I = %I + $1, stat_points = stat_points - $1 where id = $2',
                 p_stat, p_stat)
    using p_amount, c.id;
end $$;

-- Lock down: helpers are internal; player RPCs only for signed-in players.
revoke execute on all functions in schema public from public, anon;
revoke execute on function public.char_stats(uuid), public.current_hp(uuid), public.set_hp(uuid, int),
  public.write_log(uuid, text, text), public.give_xp(uuid, int), public.system_chat(text)
  from authenticated;
grant execute on function public.create_character(text, text), public.get_my_state(),
  public.allocate_stat(text, int), public.equip_item(bigint), public.unequip_item(bigint),
  public.sell_item(bigint), public.start_hunt(text), public.finish_hunt(), public.cancel_hunt(),
  public.send_chat(text), public.attack_boss(), public.my_character(), public.xp_to_next(int)
  to authenticated;

-- Realtime: chat, boss hp and the damage board push live to every player.
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.chat_messages, public.world_boss, public.boss_damage;
  end if;
end $$;
