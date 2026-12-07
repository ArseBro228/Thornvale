-- v0.1.7: inventory.
-- Bags have a size: 20 slots, +1 for every 5 Strength, plus whatever backpack you wear.
-- Backpacks are a new equipment slot. Items can be locked, sold in bulk, and are
-- left behind when the bag is full.

alter table public.item_templates drop constraint item_templates_slot_check;
alter table public.item_templates add constraint item_templates_slot_check
  check (slot in ('weapon','armor','trinket','backpack'));
alter table public.item_templates add column capacity int not null default 0;

alter table public.inventory add column locked boolean not null default false;

insert into public.item_templates (id, name, slot, rarity, min_level, value, capacity, flavor) values
('rope_satchel', 'Rope Satchel', 'backpack', 'common', 1, 8, 4, 'Knotted by someone with more patience than rope.'),
('travelers_pack', 'Traveler''s Pack', 'backpack', 'uncommon', 5, 24, 8, 'Still smells of someone else''s journey.'),
('oiled_pack', 'Oiled Leather Pack', 'backpack', 'rare', 10, 60, 12, 'Keeps the fen out. Mostly.'),
('briarweave_haversack', 'Briarweave Haversack', 'backpack', 'epic', 16, 150, 16, 'Woven from the thorns themselves. They do not prick what they carry.');

insert into public.zone_loot (zone_id, item_id, chance) values
('mossy_hollow', 'rope_satchel', 0.04),
('whisperwood', 'rope_satchel', 0.04),
('old_mill_road', 'travelers_pack', 0.03),
('weeping_fen', 'travelers_pack', 0.03),
('drowned_chapel', 'oiled_pack', 0.025),
('thornspire', 'oiled_pack', 0.025),
('heart_of_briars', 'briarweave_haversack', 0.02);

-- ---------------------------------------------------------------------------
-- Bag size
-- ---------------------------------------------------------------------------

create or replace function public.bag_capacity(cid uuid) returns int
language sql stable security definer set search_path = public as $$
  select 20 + (select s.str from public.char_stats(cid) s) / 5
       + coalesce((select round(t.capacity * i.quality_mult)::int
                     from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equipped and t.slot = 'backpack' limit 1), 0)
$$;

-- Equipped items do not take bag space.
create or replace function public.bag_used(cid uuid) returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from public.inventory where character_id = cid and not equipped
$$;

-- ---------------------------------------------------------------------------
-- Selling many at once, and locking
-- ---------------------------------------------------------------------------

-- Sells every listed item that is in the bag and not locked. Returns {count, gold}.
create or replace function public.sell_items(p_ids bigint[]) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; n int; g int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if coalesce(array_length(p_ids, 1), 0) = 0 then raise exception 'Pick something to sell'; end if;
  select count(*), coalesce(sum(public.inv_value(i, t)), 0) into n, g
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = c.id and i.id = any(p_ids) and not i.equipped and not i.locked;
  if n = 0 then raise exception 'Nothing to sell (equipped and locked items are kept)'; end if;
  delete from public.inventory
   where character_id = c.id and id = any(p_ids) and not equipped and not locked;
  update public.characters set gold = gold + g where id = c.id;
  perform public.write_log(c.id, 'info', format('Sold %s item%s for %s gold.', n, case when n = 1 then '' else 's' end, g));
  return json_build_object('count', n, 'gold', g);
end $$;

create or replace function public.lock_item(p_inventory_id bigint, p_locked boolean) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  update public.inventory set locked = p_locked where id = p_inventory_id and character_id = c.id;
  if not found then raise exception 'Item not found'; end if;
end $$;

-- Single sells respect the lock too.
create or replace function public.sell_item(p_inventory_id bigint)
returns int language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.item_templates; i public.inventory; v int;
begin
  c := public.my_character();
  select * into i from public.inventory where id = p_inventory_id and character_id = c.id and not equipped;
  if i.id is null then raise exception 'Item not found (unequip it first)'; end if;
  if i.locked then raise exception 'That item is locked. Unlock it first'; end if;
  select * into t from public.item_templates where id = i.item_id;
  v := public.inv_value(i, t);
  delete from public.inventory where id = p_inventory_id;
  update public.characters set gold = gold + v where id = c.id;
  perform public.write_log(c.id, 'info', format('Sold %s for %s gold.', public.inv_name(i, t), v));
  return v;
end $$;

-- ---------------------------------------------------------------------------
-- Loot is left behind when the bag is full
-- ---------------------------------------------------------------------------

create or replace function public.battle_conclude(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare
  c public.characters; z public.zones; loot public.item_templates; levels int; rec public.monster_records;
  mult numeric := public.reward_mult(b.kind); inv_id bigint; inv public.inventory; w record;
begin
  if b.ended_at is not null then return b; end if;
  select * into c from public.characters where id = b.character_id;
  select z2.* into z from public.zones z2 join public.monsters m on m.zone_id = z2.id where m.id = b.monster_id;
  b.ended_at := now();
  update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null
   where id = c.id;

  if b.status = 'won' then
    b.xp := round((b.monster_level * 12 + 6) * mult * (1 + public.hn(b, 'xp_pct')));
    b.gold := round((b.monster_level * 3 + floor(random() * (b.monster_level * 3 + 4))) * mult
                    * (1 + public.hn(b, 'gold_pct')));
    perform public.set_hp(c.id, b.hero_hp);
    update public.characters set gold = gold + b.gold, kills = kills + 1 where id = c.id;
    if b.mode = 'manual' then
      perform public.write_log(c.id, 'win', format('You defeated %s%s (lv %s) in %s turns. +%s XP, +%s gold.',
        case when b.kind = 'boss' or b.monster_name like 'The %' then '' else 'a ' end,
        b.monster_name, b.monster_level, b.turn, b.xp, b.gold));
    end if;
    if b.kind = 'boss' then
      select t.* into loot from public.monster_loot ml join public.item_templates t on t.id = ml.item_id
       where ml.monster_id = b.monster_id order by random() limit 1;
    else
      select t.* into loot from public.zone_loot zl join public.item_templates t on t.id = zl.item_id
       where zl.zone_id = z.id
         and random() < least(0.9, zl.chance * (case when b.kind = 'aggressive' then 3 else 1 end)
                                   * (1 + public.hn(b, 'loot_pct')))
       order by random() limit 1;
    end if;
    if loot.id is not null and public.bag_used(c.id) >= public.bag_capacity(c.id) then
      perform public.write_log(c.id, 'info', format('Your bag is full, so you leave the %s behind.', loot.name));
      loot := null;
    end if;
    if loot.id is not null then
      b.loot_item := loot.id;
      inv_id := public.roll_item(c.id, loot.id);
      select * into inv from public.inventory where id = inv_id;
      perform public.write_log(c.id, 'loot', format('Loot: %s (%s%s).', public.inv_name(inv, loot),
        coalesce(inv.rarity, loot.rarity),
        case when jsonb_typeof(inv.bonus) = 'object' and inv.bonus <> '{}'::jsonb
             then format(', %s bonus', (select count(*) from jsonb_object_keys(inv.bonus))) else '' end));
      if coalesce(inv.rarity, loot.rarity) in ('rare','epic') and not inv.enchanted then
        perform public.system_chat(format('%s found %s (%s) in %s!', c.name, public.inv_name(inv, loot),
          coalesce(inv.rarity, loot.rarity), z.name));
      end if;
    end if;
    if b.kind = 'boss' then
      perform public.system_chat(format('%s defeated %s in %s!', c.name, b.monster_name, z.name));
    end if;
    levels := public.give_xp(c.id, b.xp);
    if levels > 0 and (c.level + levels) / 5 > c.level / 5 then
      perform public.system_chat(format('%s reached level %s!', c.name, (c.level + levels) / 5 * 5));
    end if;
  elsif b.status = 'lost' then
    b.gold := -(c.gold / 10);
    update public.characters set gold = gold + b.gold where id = c.id;
    perform public.set_hp(c.id, 0);
    perform public.write_log(c.id, 'loss', format('%s (lv %s) beat you. You crawl back to safety and drop %s gold.',
      public.mthe(b), b.monster_level, -b.gold));
  else
    perform public.set_hp(c.id, b.hero_hp);
    if b.mode = 'manual' then
      perform public.write_log(c.id, 'info', format('You and %s part ways.',
        case when b.kind = 'boss' or b.monster_name like 'The %' then b.monster_name else 'the ' || b.monster_name end));
    end if;
  end if;

  -- Wear: each equipped weapon and armor has a 10% chance to lose 1 durability per fight.
  for w in
    update public.inventory i set durability = durability - 1
      from public.item_templates t
     where t.id = i.item_id and i.character_id = c.id and i.equipped and i.durability > 0 and random() < 0.10
    returning i.durability, t.name
  loop
    if w.durability = 0 then
      perform public.write_log(c.id, 'loss', format('Your %s broke! It gives nothing until you repair it (Hero tab).', w.name));
    end if;
  end loop;

  insert into public.monster_records as r (character_id, monster_id, fights, kills, deaths, fled,
                                           dmg_dealt, dmg_taken, crits, best_hit, last_win_at)
  values (c.id, b.monster_id, 1, (b.status = 'won')::int, (b.status = 'lost')::int, (b.status = 'fled')::int,
          b.dmg_dealt, b.dmg_taken, b.crits, b.best_hit, case when b.status = 'won' then now() end)
  on conflict (character_id, monster_id) do update set
    fights = r.fights + 1, kills = r.kills + excluded.kills, deaths = r.deaths + excluded.deaths,
    fled = r.fled + excluded.fled, dmg_dealt = r.dmg_dealt + excluded.dmg_dealt,
    dmg_taken = r.dmg_taken + excluded.dmg_taken, crits = r.crits + excluded.crits,
    best_hit = greatest(r.best_hit, excluded.best_hit),
    last_win_at = coalesce(excluded.last_win_at, r.last_win_at)
  returning * into rec;
  if b.status = 'won' and b.kind = 'normal' and rec.kills = public.auto_unlock_kills() then
    perform public.write_log(c.id, 'level', format('Auto-combat unlocked against the %s.', b.monster_name));
  end if;

  perform public.battle_save(b);
  delete from public.battles where character_id = c.id and status <> 'active' and id not in
    (select id from public.battles where character_id = c.id order by id desc limit 30);
  return b;
end $$;

-- State: bag size and locks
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
    'perk_effects', (select row_to_json(p) from public.perk_set(c.id) p),
    'hp', public.current_hp(c.id),
    'xp_to_next', public.xp_to_next(c.level),
    'perk_points', public.perk_points_total(c.level)
                   - coalesce((select sum(rank) from public.character_perks where character_id = c.id), 0),
    'perks', coalesce((select json_object_agg(perk_id, rank) from public.character_perks
                        where character_id = c.id), '{}'::json),
    'battle', (select row_to_json(b) from public.battles b where b.character_id = c.id and b.status = 'active'),
    'records', coalesce((select json_object_agg(r.monster_id, json_build_object(
        'fights', r.fights, 'kills', r.kills, 'deaths', r.deaths, 'fled', r.fled,
        'dmg_dealt', r.dmg_dealt, 'dmg_taken', r.dmg_taken, 'crits', r.crits, 'best_hit', r.best_hit,
        'last_win_at', r.last_win_at,
        'auto_style', public.default_auto_style() || coalesce(r.auto_style, '{}'::jsonb)))
      from public.monster_records r where r.character_id = c.id), '{}'::json),
    'server_time', now(),
    'bag', json_build_object('used', public.bag_used(c.id), 'capacity', public.bag_capacity(c.id),
                             'from_str', (select s.str from public.char_stats(c.id) s) / 5),
    'inventory', coalesce((select json_agg(json_build_object(
        'id', i.id, 'equipped', i.equipped, 'item', row_to_json(t),
        'name', public.inv_name(i, t), 'quality', i.quality, 'quality_mult', i.quality_mult,
        'rarity', coalesce(i.rarity, t.rarity), 'bonus', i.bonus, 'durability', i.durability,
        'max_durability', i.max_durability, 'enchanted', i.enchanted, 'locked', i.locked, 'acquired_at', i.acquired_at,
        'value', public.inv_value(i, t), 'repair_cost', public.repair_cost(i, t))
        order by i.equipped desc, t.slot, i.id)
      from public.inventory i join public.item_templates t on t.id = i.item_id
      where i.character_id = c.id), '[]'::json),
    'log', coalesce((select json_agg(l order by l.id desc) from
      (select id, kind, body, created_at from public.adventure_log
        where character_id = c.id order by id desc limit 30) l), '[]'::json)
  );
end $$;

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.bag_capacity(uuid), public.bag_used(uuid), public.battle_conclude(public.battles)
  from public, anon, authenticated;
revoke execute on function public.sell_items(bigint[]), public.lock_item(bigint, boolean), public.sell_item(bigint),
  public.get_my_state()
  from public, anon;
grant execute on function public.sell_items(bigint[]), public.lock_item(bigint, boolean), public.sell_item(bigint),
  public.get_my_state()
  to authenticated;
