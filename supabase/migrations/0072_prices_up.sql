-- v0.11.1: everything dearer again, and much steeper with item level (Arsen's update 7, point 1).
-- Level-40 gear should be out of reach for a level-20 hero, so prices now grow with the square of
-- the item level. All numbers are guesses to tune. Safe to run again: shop and Junk Dealer prices
-- are recomputed from item values; one-time scales are remembered in price_flags ('v0111_scale').
--
-- * price_scale(level) = 1.5 + (level / 10)^2: x1.5 at level 1, x2.5 at 10, x5.5 at 20, x10.5 at 30,
--   x17.5 at 40.
-- * Shops: value x (4 + level / 4) x price_scale(level). A level-20 sword ~5.5x dearer than before,
--   a level-30 one ~10x.
-- * Junk Dealer goods (oddities and pawned finds): the update-6 price x price_scale(level).
--   A level-40 epic find is now around 2 million gold.
-- * Apothecary and other consumables x (1.5 + level / 20) once more.
-- * Workshop fees x2, tavern companions x2, horses x2.
-- * Smith upgrades x2, repairs x1.5, enchanting gold x2, curse lifting x2, horse and companion
--   training x2.
-- * What the Junk Dealer pays you, and monster gold, are unchanged.

create table if not exists public.price_flags (id text primary key, at timestamptz not null default now());

create or replace function public.price_scale(p_level int) returns numeric language sql immutable as $$
  select 1.5 + power(greatest(1, coalesce(p_level, 1)) / 10.0, 2)
$$;

-- Shop price of a template. Used for every shop row (and for new shop items later).
create or replace function public.shop_price(t public.item_templates) returns int language sql immutable as $$
  select least(2000000000, greatest(1, round(t.value * (4 + 0.25 * t.min_level) * public.price_scale(t.min_level))))::int
$$;

update public.shop_stock s set price = public.shop_price(t)
  from public.item_templates t where t.id = s.item_id;

create or replace function public.junk_item_price(p_kind text, t public.item_templates) returns int
language sql immutable as $$
  select least(2000000000, greatest(10, round(
    case when p_kind = 'oddity' then t.value * 3 * public.rarity_price_mult(t.rarity) * (1 + t.min_level / 10.0)
         else t.value * 4 * public.rarity_price_mult(t.rarity) * (1 + t.min_level / 20.0) end
    * public.price_scale(t.min_level))))::int
$$;

-- Wrap cost functions once: the old body is kept under a _v0110 name and the public name multiplies.
do $$
declare
  w record;
begin
  for w in select * from (values
      ('upgrade_cost', 'i public.inventory, t public.item_templates', 'int', 'i, t', 2.0),
      ('repair_cost', 'i public.inventory, t public.item_templates', 'int', 'i, t', 1.5),
      ('curse_lift_cost', 'p_inv bigint', 'int', 'p_inv', 2.0),
      ('mount_train_cost', 'i public.inventory, track text', 'int', 'i, track', 2.0),
      ('companion_train_cost', 'm public.mercenaries, p_from int, p_to int', 'bigint', 'm, p_from, p_to', 2.0)
    ) as v(fn, args, ret, call, k)
  loop
    if to_regproc('public.' || w.fn || '_v0110') is null then
      execute format('alter function public.%I(%s) rename to %I', w.fn, w.args, w.fn || '_v0110');
    end if;
    execute format($f$create or replace function public.%I(%s) returns %s language sql stable as
      'select least(%s, ceil(public.%I(%s)::numeric * %s))::%s'$f$,
      w.fn, w.args, w.ret, case when w.ret = 'int' then '2147483647' else '9000000000000000000' end,
      w.fn || '_v0110', w.call, w.k, w.ret);
  end loop;
end $$;

-- Enchanting gold x2 (essence and gems unchanged).
create or replace function public.ench_cost(p_tier integer, p_lines integer, p_targeted boolean)
returns jsonb language sql immutable as $$
  select case when p_targeted
    then jsonb_build_object('essence', 6 * p_lines, 'cutgem', p_lines, 'gold', 120 * p_tier * p_lines)
    else jsonb_build_object('essence', 2 * p_lines, 'cutgem', 0, 'gold', 30 * p_tier * p_lines) end
$$;

do $$
begin
  if not exists (select 1 from public.price_flags where id = 'v0111_scale') then
    update public.consumables set price = greatest(1, round(price * (1.5 + min_level / 20.0)))::int;
    update public.recipes set gold = gold * 2;
    update public.mercenaries set base_cost = base_cost * 2, level_cost = level_cost * 2;
    update public.mounts set price = price * 2;
    insert into public.price_flags (id) values ('v0111_scale');
  end if;
end $$;
