-- v0.11.4: drop items on the ground; anyone in the same place can pick them up (Arsen's update 7,
-- point 4). Numbers are guesses. Safe to run again.
-- * drop_item(id): an unlocked bag item goes onto the ground where you stand (your current place,
--   zone or city). It lies there for 30 minutes (ground_ttl), then crumbles away for good.
-- * ground_here(): what lies around you, newest first. pick_up(id): first come, first served,
--   if you have bag room. The item keeps everything it had (quality, rarity, bonuses,
--   enchantments, upgrades, runes, durability, and a hidden curse stays hidden).
-- * Socketed runes stay with the dropper (loose). Not during a fight. Worn and locked items cannot be dropped.

create table if not exists public.ground_items (
  id          bigint primary key,           -- the inventory row's id, kept for the pick-up
  zone_id     text not null,
  item        jsonb not null,               -- the inventory row as it was
  item_id     text not null,
  name        text not null,
  rarity      text,
  dropped_by  uuid,
  dropper     text,
  dropped_at  timestamptz not null default now(),
  expires_at  timestamptz not null
);
create index if not exists ground_items_zone_idx on public.ground_items (zone_id, expires_at);
alter table public.ground_items enable row level security;

create or replace function public.ground_ttl() returns interval language sql immutable as $$ select interval '30 minutes' $$;

-- A picked-up shield must not roll new Spikes: skip the spikes roll while restoring a row.
create or replace function public.inventory_spikes() returns trigger language plpgsql as $$
declare sl text;
begin
  if current_setting('tv.restore', true) = 'on' then return new; end if;
  if new.rarity is null or new.rarity = 'trash' then return new; end if;
  if jsonb_typeof(new.bonus) = 'object' and new.bonus ? 'spikes' then return new; end if;
  select slot into sl from public.item_templates where id = new.item_id;
  if sl is distinct from 'shield' or random() >= 0.20 then return new; end if;
  new.bonus := coalesce(case when jsonb_typeof(new.bonus) = 'object' then new.bonus end, '{}'::jsonb)
    || jsonb_build_object('spikes', round((0.02 + random()::numeric * 0.04) * (1 + 0.15 * greatest(0, public.rarity_rank(new.rarity) - 1)), 3));
  return new;
end $$;

drop function if exists public.drop_item(bigint);
create or replace function public.drop_item(p_inv bigint) returns text
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); i public.inventory; t public.item_templates;
begin
  if c.id is null then raise exception 'No hero'; end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Not in the middle of a fight';
  end if;
  select * into i from public.inventory where id = p_inv and character_id = c.id for update;
  if i.id is null then raise exception 'That item is not in your bag'; end if;
  select * into t from public.item_templates where id = i.item_id;
  if i.equipped or i.equip_slot is not null then raise exception 'Take off % first', t.name; end if;
  if i.locked then raise exception '% is locked', t.name; end if;
  -- Socketed runes stay with you, loose, and their stats leave the item.
  if exists (select 1 from public.character_runes where socketed_in = i.id) then
    update public.character_runes set socketed_in = null where socketed_in = i.id;
    perform public.rune_sync(i.id);
    select * into i from public.inventory where id = p_inv;
  end if;
  delete from public.ground_items where expires_at < now();
  insert into public.ground_items (id, zone_id, item, item_id, name, rarity, dropped_by, dropper, expires_at)
  values (i.id, c.location, to_jsonb(i), i.item_id, public.inv_name(i, t), coalesce(i.rarity, t.rarity), c.id, c.name, now() + public.ground_ttl());
  delete from public.inventory where id = i.id;
  perform public.write_log(c.id, 'info', format('You drop %s on the ground. It will lie there for %s minutes.',
    public.inv_name(i, t), extract(epoch from public.ground_ttl())::int / 60));
  return public.inv_name(i, t);
end $$;

create or replace function public.ground_here() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', g.id, 'item_id', g.item_id, 'name', g.name, 'rarity', g.rarity, 'dropper', g.dropper,
           'mine', g.dropped_by = c.id, 'dropped_at', g.dropped_at, 'expires_at', g.expires_at,
           'quality', g.item ->> 'quality', 'enchanted', coalesce((g.item ->> 'enchanted')::boolean, false),
           'upgrade', coalesce((g.item ->> 'upgrade')::int, 0),
           'bonus', case when jsonb_typeof(g.item -> 'bonus') = 'object' then g.item -> 'bonus' else '{}'::jsonb end,
           'quality_mult', (g.item ->> 'quality_mult')::numeric,
           'durability', (g.item ->> 'durability')::int, 'max_durability', (g.item ->> 'max_durability')::int)
         order by g.dropped_at desc), '[]'::jsonb)
    from public.my_character() c join public.ground_items g on g.zone_id = c.location and g.expires_at > now()
$$;

create or replace function public.pick_up(p_id bigint) returns text
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); g public.ground_items; r public.inventory;
begin
  if c.id is null then raise exception 'No hero'; end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Not in the middle of a fight';
  end if;
  if public.bag_used(c.id) >= public.bag_capacity(c.id) then raise exception 'Your bag is full'; end if;
  delete from public.ground_items where id = p_id and zone_id = c.location and expires_at > now() returning * into g;
  if g.id is null then raise exception 'Someone was quicker, or it has crumbled away'; end if;
  r := jsonb_populate_record(null::public.inventory, g.item);
  r.character_id := c.id; r.equipped := false; r.equip_slot := null; r.locked := false;
  perform set_config('tv.restore', 'on', true);
  insert into public.inventory overriding system value select r.*;
  perform set_config('tv.restore', 'off', true);
  perform public.write_log(c.id, 'loot', case when g.dropped_by = c.id
    then format('You pick %s back up.', g.name)
    else format('You pick up %s that %s left on the ground.', g.name, coalesce(g.dropper, 'someone')) end);
  if g.dropped_by is distinct from c.id and g.dropped_by is not null then
    perform public.write_log(g.dropped_by, 'info', format('%s picked up the %s you dropped.', c.name, g.name));
  end if;
  return g.name;
end $$;

revoke all on public.ground_items from anon, authenticated;
grant execute on function public.drop_item(bigint), public.ground_here(), public.pick_up(bigint) to authenticated;
