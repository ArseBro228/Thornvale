-- v0.14.1: prices tied to what a hero earns, and gear attributes filled in (Arsen's ask: rebalance
-- item stats, rework the economy and item pricing so prices fit progression). Re-runnable.
--
-- The yardstick: an ordinary fight at level L brings about 6 x L + 5 gold (the gold itself plus what
-- the loot sells for). fight_income(L) below is that number; every price here is a count of fights.
--
-- * Shop gear: unchanged up to about level 12. Above that the old curve ran away (a level 30 weapon
--   cost about 600 fights, a full set more than twice everything earned on the way from 30 to 35).
--   Now a piece costs about 90 fights at level 20 and 120 at level 30, so a full shop set of your tier
--   takes about half of what you earn while you level through it.
-- * Medicine, mana potions and other consumables: about one fight's income each at their level
--   (a Phoenix Draught cost 24 fights). Never dearer than before.
-- * Arrows: about a tenth of a fight's income per fight's worth of shooting (a Thorn quiver cost
--   more per arrow than a fight paid).
-- * Junk Dealer goods follow the same gentler curve. Recipes for consumables and arrows never cost
--   more gold than a third of the shop price of what they make.
-- * Gear attributes: Resolve and Spirit were on almost no item, and heavy and medium armor carried
--   a single attribute. Each armor family now carries two, shields and necklaces carry Resolve.

create table if not exists public.migration_flags (id text primary key, done_at timestamptz not null default now());

create or replace function public.fight_income(p_level int) returns numeric language sql immutable as $$
  select 6.0 * greatest(1, coalesce(p_level, 1)) + 5
$$;

-- Junk Dealer scale: the old square curve up to level 10, a gentle slope after.
create or replace function public.price_scale(p_level int) returns numeric language sql immutable as $$
  select least(1.5 + power(greatest(1, coalesce(p_level, 1)) / 10.0, 2),
               2.5 + greatest(0, coalesce(p_level, 1) - 10) / 40.0)
$$;

-- Shop price of a template: the old curve while it is the cheaper one (to about level 12), then
-- value x 26 x L / (L + 2.5), which works out near 25 x L^2 gold for a weapon or chest piece.
-- Arrows are ammunition, not gear: a quiver costs three times its sale value.
create or replace function public.shop_price(t public.item_templates) returns int language sql immutable as $$
  select least(2000000000, greatest(1, round(
    case when t.slot = 'arrows' then t.value * 3.0
         else t.value * least((4 + 0.25 * t.min_level) * (1.5 + power(greatest(1, t.min_level) / 10.0, 2)),
                              26.0 * greatest(1, t.min_level) / (greatest(1, t.min_level) + 2.5)) end)))::int
$$;

update public.shop_stock s set price = public.shop_price(t)
  from public.item_templates t where t.id = s.item_id and s.price is distinct from public.shop_price(t);

-- Consumables: a count of fights at their level, never more than before.
update public.consumables c
   set price = least(c.price, greatest(1, round(public.fight_income(c.min_level)
                 * case c.slot when 'heal' then 0.8 * (1 + coalesce(c.mana_pct, 0)) when 'mana' then 0.7 else 1.0 end))::int);

-- Recipes for consumables and arrows: gold at most a third of the shop price of the batch.
update public.recipes r
   set gold = least(r.gold, greatest(1, round(0.35 * c.price * r.out_qty))::int)
  from public.consumables c where r.out_kind = 'consumable' and c.id = r.out_id;
update public.recipes r
   set gold = least(r.gold, greatest(1, round(0.35 * public.shop_price(t) * r.out_qty))::int)
  from public.item_templates t where r.out_kind = 'item' and t.id = r.out_id and t.slot = 'arrows';

-- ---------------------------------------------------------------------------
-- Gear attributes (once)
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from public.migration_flags where id = 'v0141_item_attrs') then return; end if;
  -- Heavy armor: Strength, and now Vitality (half as much).
  update public.item_templates set vit = vit + greatest(1, ceil(str / 2.0))::int
   where armor_type = 'heavy' and slot in ('chest', 'head', 'legs', 'feet', 'hands', 'shoulders') and str > 0 and vit = 0;
  -- Medium armor: Vitality, and now Dexterity (half as much).
  update public.item_templates set dex = dex + greatest(1, ceil(vit / 2.0))::int
   where armor_type = 'medium' and slot in ('chest', 'head', 'legs', 'feet', 'hands', 'shoulders') and vit > 0 and dex = 0;
  -- Robes: Intellect and Spirit, and Resolve on the chest piece.
  update public.item_templates set resolve = resolve + greatest(1, ceil(intellect / 2.0))::int
   where armor_type = 'robe' and slot = 'chest' and intellect > 0 and resolve = 0;
  -- Shields: Vitality, and now as much Resolve.
  update public.item_templates set resolve = resolve + greatest(1, vit)
   where slot = 'shield' and resolve = 0;
  -- Necklaces: Resolve worth a quarter of what they already carry.
  update public.item_templates set resolve = resolve + greatest(1, ceil((str + dex + agi + intellect + spirit + vit) / 4.0))::int
   where slot = 'necklace' and resolve = 0;
  insert into public.migration_flags (id) values ('v0141_item_attrs');
end $$;
