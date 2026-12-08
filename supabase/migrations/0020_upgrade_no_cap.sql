-- v0.3.3: Smith upgrades have no cap.
--   * Gear can be upgraded past +5 forever. Each level still adds 8% to the item's base stats.
--   * Each level costs 50% more than the linear price did, compounding:
--       cost = max(10 x (n+1), value x 0.6 x (n+1)) x 1.5^n   (n = current level)
--     e.g. an item worth 100: +1 60g, +2 195g, +5 ~2k, +10 ~40k, +15 ~557k, +20 ~6.7M, +30 ~764M.
--   * Overflow-safe: the price stops at the largest gold amount a hero can hold (2,147,483,647),
--     the exponent is clamped, and stat math already clamps (0013, belt_stats in 0018).
-- Applies to every upgradable item (tomes still can't be upgraded). Existing upgrades are kept.

-- "No cap" for clients: a number no one will reach. The server no longer checks it.
create or replace function public.upgrade_max() returns int language sql immutable as $$ select 1000000 $$;

create or replace function public.upgrade_cost(i public.inventory, t public.item_templates) returns int
language sql immutable as $$
  select case when t.slot = 'tome' then 0
              else least(2147483647::numeric,
                     ceil(greatest(10 * (i.upgrade + 1)::numeric,
                                   public.inv_value(i, t)::numeric * 0.6 * (i.upgrade + 1))
                          * power(1.5::numeric, least(i.upgrade, 200))))::int end
$$;

create or replace function public.upgrade_item(p_inventory_id bigint) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; i public.inventory; t public.item_templates; cost int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Finish your fight first';
  end if;
  select * into i from public.inventory where id = p_inventory_id and character_id = c.id for update;
  if i.id is null then raise exception 'Item not found'; end if;
  select * into t from public.item_templates where id = i.item_id;
  if t.slot = 'tome' then raise exception 'Tomes cannot be upgraded'; end if;
  if i.upgrade >= 1000000 then raise exception 'That item cannot take any more'; end if;
  cost := public.upgrade_cost(i, t);
  if c.gold < cost then raise exception 'Upgrading costs % gold', cost; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.characters set gold = gold - cost where id = c.id;
  update public.inventory set upgrade = upgrade + 1, quality_mult = quality_mult + public.upgrade_step()
   where id = i.id returning * into i;
  perform public.write_log(c.id, 'loot', format('The smith hammers your gear into %s for %s gold.',
    public.inv_name(i, t), cost));
  return i.upgrade;
end $$;
