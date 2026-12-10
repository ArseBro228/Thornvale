-- v0.10.1: rarities shift down a tier (Arsen's update 6, point 6). Safe to run again: the shift
-- itself runs once (remembered in migration_flags).
--
-- * The lowest tier is now called Junk (its id stays 'trash').
-- * Every item that was Common is now Junk, and the rest move down with it:
--   Uncommon -> Common, Rare -> Uncommon, Epic -> Rare, Legendary -> Epic, Mythical -> Legendary.
--   Item templates, items heroes own and auction listings all shift, so an item keeps its stats and
--   value; only its tier name changes. Mythical is left for the very luckiest rolls.
-- * What that changes in play (the early game gets harder, as Arsen asked):
--   - Drops of Junk base (most early loot and all market gear) roll no bonus attributes at all, and
--     only 6% of them rise to Common.
--   - Old Uncommon drops (now Common) carry a bonus attribute 30% of the time instead of always.
--   - Each tier step is a little rarer: 5% (was 6%) to rise a tier below Epic, 1.5% to Epic and
--     Legendary (was 2%), 8% to Mythical (was 10%).
--   - Items below their base tier (Junk rolled from Common or better) still lose 25% of their stats;
--     an item rolled at its own Junk base keeps full stats, so crafting still beats the market.
--   - Disenchanting and rune sockets follow the tier: lower tiers give less essence.
-- * Belts keep their extra use per fight from Epic up (it was Legendary up), so no belt loses one.

create table if not exists public.migration_flags (id text primary key, at timestamptz not null default now());
alter table public.migration_flags enable row level security;

create or replace function public.rarity_down(r text) returns text language sql immutable as $$
  select case r when 'common' then 'trash' when 'uncommon' then 'common' when 'rare' then 'uncommon'
                when 'epic' then 'rare' when 'legendary' then 'epic' when 'mythical' then 'legendary' else r end
$$;

do $$
begin
  if not exists (select 1 from public.migration_flags where id = 'v0101_rarity_shift') then
    update public.item_templates set rarity = public.rarity_down(rarity) where rarity <> 'trash';
    update public.inventory set rarity = public.rarity_down(rarity) where rarity is not null and rarity <> 'trash';
    update public.auction_listings set rarity = public.rarity_down(rarity) where rarity is not null and rarity <> 'trash';
    insert into public.migration_flags (id) values ('v0101_rarity_shift');
  end if;
end $$;

-- An item rolled at its own Junk base is plain, not weakened.
create or replace function public.rarity_stat_mult(rolled text, base text) returns numeric
language sql immutable as $$
  select case when rolled = 'trash' and base <> 'trash' then 0.75
              else 1 + 0.1 * greatest(0, public.rarity_rank(rolled) - public.rarity_rank(base)) end::numeric
$$;

-- Rarer steps up.
do $$
declare src text; a text := 'step := case public.rarity_next(rar) when ''legendary'' then 0.02 when ''mythical'' then 0.10 else 0.06 end;';
        b text := 'step := case public.rarity_next(rar) when ''epic'' then 0.015 when ''legendary'' then 0.015 when ''mythical'' then 0.08 else 0.05 end;';
begin
  src := pg_get_functiondef('public.roll_item(uuid,text)'::regprocedure);
  if position(b in src) = 0 then
    if position(a in src) = 0 then raise exception 'roll_item changed: patch the steps by hand'; end if;
    execute replace(src, a, b);
  end if;
end $$;

-- Belts: the extra use now starts at Epic.
do $$
declare src text;
begin
  src := pg_get_functiondef('public.belt_stats'::regproc);
  if position('public.rarity_rank(''legendary'')' in src) > 0 then
    execute replace(src, 'public.rarity_rank(''legendary'')', 'public.rarity_rank(''epic'')');
  end if;
end $$;

-- Rune sockets: Common 1, Uncommon 1, Rare 2, Epic and up 3.
create or replace function public.rune_sockets(p_inv bigint) returns integer
language sql stable security definer set search_path = public as $$
  select case when not (t.slot = any(public.ench_slots())) then 0
              else case coalesce(i.rarity, t.rarity) when 'trash' then 0 when 'common' then 1 when 'uncommon' then 1
                     when 'rare' then 2 else 3 end end
    from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = p_inv
$$;

-- The Junk Dealer's pawned finds stay the good stuff (Uncommon and up, after the shift).
do $$
declare src text;
begin
  src := pg_get_functiondef('public.junk_refresh'::regproc);
  if position('x.rarity in (''rare'', ''epic'', ''legendary'')' in src) > 0 then
    execute replace(src, 'x.rarity in (''rare'', ''epic'', ''legendary'')', 'x.rarity in (''uncommon'', ''rare'', ''epic'', ''legendary'')');
  end if;
end $$;
