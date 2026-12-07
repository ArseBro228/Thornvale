-- v0.1.6: admin panel.
-- Admins can look up any hero and give XP, gold, stat points and items, heal them,
-- take items away, and make other heroes admin. Every admin action is logged.
-- Admin rights are checked inside every function here; the tables are not readable
-- from the browser at all.

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.admins (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  added_at   timestamptz not null default now(),
  added_by   text
);
alter table public.admins enable row level security;  -- no policies: invisible to players

create table public.admin_actions (
  id           bigint generated always as identity primary key,
  admin_name   text not null,
  target_id    uuid references public.characters(id) on delete set null,
  target_name  text,
  action       text not null,
  detail       text not null,
  created_at   timestamptz not null default now()
);
alter table public.admin_actions enable row level security;
revoke all on public.admins, public.admin_actions from anon, authenticated;

-- Makes the first admin. Arsen's hero.
insert into public.admins (user_id, added_by)
select user_id, 'setup' from public.characters where lower(name) = 'wardensen'
on conflict do nothing;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and exists (select 1 from public.admins where user_id = auth.uid())
$$;

-- Raises unless the caller is an admin; returns the admin's hero name for the log.
create or replace function public.admin_check() returns text
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Admins only'; end if;
  return coalesce((select name from public.characters where user_id = auth.uid()), 'admin');
end $$;

create or replace function public.admin_target(p_char uuid) returns public.characters
language plpgsql stable security definer set search_path = public as $$
declare c public.characters;
begin
  select * into c from public.characters where id = p_char;
  if c.id is null then raise exception 'No such hero'; end if;
  return c;
end $$;

create or replace function public.admin_note(who text, c public.characters, act text, det text) returns void
language sql security definer set search_path = public as $$
  insert into public.admin_actions (admin_name, target_id, target_name, action, detail)
  values (who, c.id, c.name, act, left(det, 300));
  delete from public.admin_actions where id < (select max(id) - 2000 from public.admin_actions);
$$;

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

-- Heroes whose name contains p_query (all heroes, newest first, when empty).
create or replace function public.admin_find(p_query text default '') returns json
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_check();
  return coalesce((select json_agg(r) from (
    select c.id, c.name, c.class, c.level, c.gold, c.kills, c.created_at,
           exists (select 1 from public.admins a where a.user_id = c.user_id) as is_admin
      from public.characters c
     where coalesce(p_query, '') = '' or c.name ilike '%' || p_query || '%'
     order by (lower(c.name) = lower(coalesce(p_query, ''))) desc, c.created_at desc
     limit 40) r), '[]'::json);
end $$;

-- Everything about one hero.
create or replace function public.admin_hero(p_char uuid) returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; st record;
begin
  perform public.admin_check();
  c := public.admin_target(p_char);
  select * into st from public.char_stats(c.id);
  return json_build_object(
    'character', row_to_json(c),
    'stats', row_to_json(st),
    'hp', public.current_hp(c.id),
    'xp_to_next', public.xp_to_next(c.level),
    'is_admin', exists (select 1 from public.admins a where a.user_id = c.user_id),
    'character_created', c.created_at,
    'is_guest', coalesce((select u.is_anonymous from auth.users u where u.id = c.user_id), false),
    'inventory', coalesce((select json_agg(json_build_object(
        'id', i.id, 'equipped', i.equipped, 'item', row_to_json(t),
        'name', public.inv_name(i, t), 'quality', i.quality, 'quality_mult', i.quality_mult,
        'rarity', coalesce(i.rarity, t.rarity), 'bonus', i.bonus, 'durability', i.durability,
        'max_durability', i.max_durability, 'enchanted', i.enchanted,
        'value', public.inv_value(i, t), 'repair_cost', public.repair_cost(i, t))
        order by i.equipped desc, t.slot, i.id)
      from public.inventory i join public.item_templates t on t.id = i.item_id
      where i.character_id = c.id), '[]'::json),
    'log', coalesce((select json_agg(l order by l.id desc) from
      (select id, kind, body, created_at from public.adventure_log
        where character_id = c.id order by id desc limit 20) l), '[]'::json)
  );
end $$;

create or replace function public.admin_history(p_limit int default 50) returns json
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_check();
  return coalesce((select json_agg(a order by a.id desc) from
    (select * from public.admin_actions order by id desc limit least(greatest(p_limit, 1), 200)) a), '[]'::json);
end $$;

-- ---------------------------------------------------------------------------
-- Giving
-- ---------------------------------------------------------------------------

create or replace function public.admin_give_xp(p_char uuid, p_amount int) returns int
language plpgsql security definer set search_path = public as $$
declare who text; c public.characters; gained int;
begin
  who := public.admin_check();
  c := public.admin_target(p_char);
  if p_amount is null or p_amount < 1 or p_amount > 10000000 then raise exception 'XP must be 1 to 10,000,000'; end if;
  gained := public.give_xp(c.id, p_amount);
  perform public.write_log(c.id, 'info', format('The keepers of Thornvale granted you %s XP.', p_amount));
  perform public.admin_note(who, c, 'xp', format('+%s XP (%s level%s gained)', p_amount, gained,
                                                 case when gained = 1 then '' else 's' end));
  return gained;
end $$;

-- Positive gives gold, negative takes it (never below 0).
create or replace function public.admin_give_gold(p_char uuid, p_amount int) returns int
language plpgsql security definer set search_path = public as $$
declare who text; c public.characters; new_gold int;
begin
  who := public.admin_check();
  c := public.admin_target(p_char);
  if p_amount is null or p_amount = 0 or abs(p_amount) > 100000000 then
    raise exception 'Gold must be between -100,000,000 and 100,000,000, and not 0';
  end if;
  update public.characters set gold = greatest(0, gold + p_amount) where id = c.id returning gold into new_gold;
  perform public.write_log(c.id, 'info', case when p_amount > 0
    then format('The keepers of Thornvale granted you %s gold.', p_amount)
    else format('The keepers of Thornvale took %s gold.', c.gold - new_gold) end);
  perform public.admin_note(who, c, 'gold', format('%s%s gold (now %s)',
                                                   case when p_amount > 0 then '+' else '' end, p_amount, new_gold));
  return new_gold;
end $$;

create or replace function public.admin_give_points(p_char uuid, p_amount int) returns int
language plpgsql security definer set search_path = public as $$
declare who text; c public.characters; n int;
begin
  who := public.admin_check();
  c := public.admin_target(p_char);
  if p_amount is null or p_amount = 0 or abs(p_amount) > 1000 then raise exception 'Stat points must be -1000 to 1000, and not 0'; end if;
  update public.characters set stat_points = greatest(0, stat_points + p_amount) where id = c.id returning stat_points into n;
  if p_amount > 0 then
    perform public.write_log(c.id, 'info', format('The keepers of Thornvale granted you %s stat points.', p_amount));
  end if;
  perform public.admin_note(who, c, 'stat_points', format('%s%s stat points (now %s)',
                                                          case when p_amount > 0 then '+' else '' end, p_amount, n));
  return n;
end $$;

create or replace function public.admin_heal(p_char uuid) returns int
language plpgsql security definer set search_path = public as $$
declare who text; c public.characters; m int;
begin
  who := public.admin_check();
  c := public.admin_target(p_char);
  select max_hp into m from public.char_stats(c.id);
  perform public.set_hp(c.id, m);
  perform public.admin_note(who, c, 'heal', format('healed to %s HP', m));
  return m;
end $$;

-- Gives an item. With p_random the item is rolled exactly like a monster drop.
-- Otherwise quality, rarity, Thornblessed and bonus attributes are set by hand.
create or replace function public.admin_give_item(
  p_char uuid, p_item text, p_count int default 1, p_random boolean default true,
  p_quality text default 'normal', p_rarity text default null, p_enchanted boolean default false,
  p_bonus jsonb default '{}'
) returns int
language plpgsql security definer set search_path = public as $$
declare
  who text; c public.characters; t public.item_templates; qm numeric; dur int; k text; b jsonb := '{}';
  allowed text[] := array['str','agi','intellect','vit','atk','def','hp_pct','crit','dodge','speed','double','lifesteal'];
  first_name text;
begin
  who := public.admin_check();
  c := public.admin_target(p_char);
  select * into t from public.item_templates where id = p_item;
  if t.id is null then raise exception 'No such item'; end if;
  if p_count is null or p_count < 1 or p_count > 20 then raise exception 'Give 1 to 20 at a time'; end if;

  if not p_random then
    if p_quality not in ('crude','normal','fine','superior','masterwork') then raise exception 'Unknown quality'; end if;
    if p_rarity is not null and p_rarity not in ('common','uncommon','rare','epic') then raise exception 'Unknown rarity'; end if;
    for k in select jsonb_object_keys(coalesce(p_bonus, '{}')) loop
      if not (k = any(allowed)) then raise exception 'Unknown bonus %', k; end if;
      if jsonb_typeof(p_bonus->k) <> 'number' then raise exception 'Bonus % must be a number', k; end if;
      b := b || jsonb_build_object(k, (p_bonus->>k)::numeric);
    end loop;
    qm := case p_quality when 'crude' then 0.85 when 'normal' then 1 when 'fine' then 1.1
                         when 'superior' then 1.2 else 1.3 end;
    if t.slot in ('weapon','armor') then dur := round(60 * qm); end if;
  end if;

  for n in 1 .. p_count loop
    if p_random then
      perform public.roll_item(c.id, t.id);
    else
      insert into public.inventory (character_id, item_id, quality, quality_mult, rarity, bonus,
                                    durability, max_durability, enchanted)
      values (c.id, t.id, p_quality, qm, coalesce(p_rarity, t.rarity), b, dur, dur, coalesce(p_enchanted, false));
    end if;
  end loop;

  select public.inv_name(i, t) into first_name from public.inventory i
   where i.character_id = c.id order by i.id desc limit 1;
  perform public.write_log(c.id, 'loot', format('The keepers of Thornvale gave you %s%s.',
                                                case when p_count > 1 then p_count || ' x ' else '' end,
                                                case when p_random then t.name else first_name end));
  perform public.admin_note(who, c, 'item', format('%s x %s (%s)', p_count,
    case when p_random then t.name else first_name end,
    case when p_random then 'random roll'
         else concat_ws(', ', coalesce(p_rarity, t.rarity), nullif(b::text, '{}')) end));
  return p_count;
end $$;

create or replace function public.admin_take_item(p_char uuid, p_inventory_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare who text; c public.characters; nm text;
begin
  who := public.admin_check();
  c := public.admin_target(p_char);
  select public.inv_name(i, t) into nm from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.id = p_inventory_id and i.character_id = c.id;
  if nm is null then raise exception 'That hero does not have that item'; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));  -- lock in HP before max HP may drop
  delete from public.inventory where id = p_inventory_id;
  perform public.write_log(c.id, 'info', format('The keepers of Thornvale took your %s.', nm));
  perform public.admin_note(who, c, 'take_item', nm);
end $$;

create or replace function public.admin_set_admin(p_char uuid, p_admin boolean) returns void
language plpgsql security definer set search_path = public as $$
declare who text; c public.characters;
begin
  who := public.admin_check();
  c := public.admin_target(p_char);
  if p_admin then
    if coalesce((select is_anonymous from auth.users where id = c.user_id), false) then
      raise exception 'Guest heroes cannot be admins. They need to save the hero with an email first';
    end if;
    insert into public.admins (user_id, added_by) values (c.user_id, who) on conflict do nothing;
  else
    if c.user_id = auth.uid() then raise exception 'You cannot remove yourself'; end if;
    delete from public.admins where user_id = c.user_id;
  end if;
  perform public.admin_note(who, c, 'admin', case when p_admin then 'made admin' else 'removed as admin' end);
end $$;

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.admin_check(), public.admin_target(uuid),
  public.admin_note(text, public.characters, text, text)
  from public, anon, authenticated;
revoke execute on function public.is_admin(), public.admin_find(text), public.admin_hero(uuid),
  public.admin_history(int), public.admin_give_xp(uuid, int), public.admin_give_gold(uuid, int),
  public.admin_give_points(uuid, int), public.admin_heal(uuid),
  public.admin_give_item(uuid, text, int, boolean, text, text, boolean, jsonb),
  public.admin_take_item(uuid, bigint), public.admin_set_admin(uuid, boolean)
  from public, anon;
grant execute on function public.is_admin(), public.admin_find(text), public.admin_hero(uuid),
  public.admin_history(int), public.admin_give_xp(uuid, int), public.admin_give_gold(uuid, int),
  public.admin_give_points(uuid, int), public.admin_heal(uuid),
  public.admin_give_item(uuid, text, int, boolean, text, text, boolean, jsonb),
  public.admin_take_item(uuid, bigint), public.admin_set_admin(uuid, boolean)
  to authenticated;
