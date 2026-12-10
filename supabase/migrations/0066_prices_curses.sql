-- v0.10.0: dearer everything, and hidden curses on Junk Dealer goods (Arsen's update 6, point 5).
-- All numbers are guesses to tune. Safe to run again (prices are recomputed from item values, not
-- multiplied twice; consumable, recipe and tavern prices are scaled once, remembered in a flag).
--
-- Prices
-- * Market shops: value x (4 + level / 4) instead of x3. Level 1 gear costs about 40% more, level 20
--   gear 3 times as much, level 30 gear almost 4 times. Quivers follow the same rule.
-- * Apothecary and other consumables: x (2 + level / 20), so a bandage is 8 gold and the strongest
--   draughts cost 3-4 times what they did.
-- * Workshop fees x2, tavern companions x2.
-- * Junk Dealer: oddities cost value x 3 x rarity x (1 + level / 10), pawned finds value x 4 x rarity
--   x (1 + level / 20), where rarity is 1 (common), 1.6, 2.5, 4 (epic), 6.5, 10 (mythical).
--   A level-40 epic find now costs about 110,000 gold instead of 9,000.
-- * What the Junk Dealer pays you is unchanged.
--
-- Curses
-- * Oddities have a 35% chance, pawned finds 25%, to carry a hidden curse. Nothing shows it when you
--   buy: the item looks like any other. Its harm works from the moment you wear it, so watch your
--   numbers. After your first fight wearing it, the curse shows itself (journal + item card).
-- * 10 curses: lower attributes, attack, armor or max HP, fumbling crits, clumsiness, less XP, gold
--   or loot, slower hunts, weaker skills and spells. Stronger on higher-level items.
-- * A known curse can be lifted at the Smith for 5 x the item's value (at least 200 gold).

-- ---------------------------------------------------------------------------
-- Prices
-- ---------------------------------------------------------------------------
create table if not exists public.price_flags (id text primary key, at timestamptz not null default now());
alter table public.price_flags enable row level security;

update public.shop_stock s set price = greatest(1, round(t.value * (4 + 0.25 * t.min_level)))::int
  from public.item_templates t where t.id = s.item_id;

do $$
begin
  if not exists (select 1 from public.price_flags where id = 'v0100_scale') then
    update public.consumables set price = greatest(1, round(price * (2 + min_level / 20.0)))::int;
    update public.recipes set gold = gold * 2;
    update public.mercenaries set base_cost = base_cost * 2, level_cost = level_cost * 2;
    insert into public.price_flags (id) values ('v0100_scale');
  end if;
end $$;

create or replace function public.rarity_price_mult(r text) returns numeric language sql immutable as $$
  select case r when 'trash' then 0.5 when 'common' then 1 when 'uncommon' then 1.6 when 'rare' then 2.5
                when 'epic' then 4 when 'legendary' then 6.5 when 'mythical' then 10 else 1 end::numeric
$$;
create or replace function public.junk_item_price(p_kind text, t public.item_templates) returns int
language sql immutable as $$
  select least(2000000000, greatest(10, round(
    case when p_kind = 'oddity' then t.value * 3 * public.rarity_price_mult(t.rarity) * (1 + t.min_level / 10.0)
         else t.value * 4 * public.rarity_price_mult(t.rarity) * (1 + t.min_level / 20.0) end)))::int
$$;

-- ---------------------------------------------------------------------------
-- Curses
-- ---------------------------------------------------------------------------
alter table public.inventory add column if not exists curse jsonb;
create index if not exists inventory_cursed_idx on public.inventory (character_id) where curse is not null;

create table if not exists public.curses (
  id     text primary key,
  name   text not null,
  blurb  text not null,
  -- attribute penalties per item level (str, agi, intellect, vit, atk, def), rounded, at least 1
  stats  jsonb not null default '{}',
  -- effect penalties (same keys as the skill tree: atk_pct, hp_pct, crit, xp_pct ...), x (1 + level / 40)
  fx     jsonb not null default '{}',
  weight int not null default 10
);
alter table public.curses enable row level security;
drop policy if exists "content is public" on public.curses;
create policy "content is public" on public.curses for select using (true);
grant select on public.curses to anon, authenticated;

insert into public.curses (id, name, blurb, stats, fx, weight) values
  ('frailty',  'Curse of Frailty',  'Your blood runs thin while you wear it.', '{"vit": 0.25}', '{"hp_pct": -0.08}', 10),
  ('weakness', 'Curse of Weakness', 'Your arms forget their strength.', '{"str": 0.25}', '{"atk_pct": -0.06}', 10),
  ('rust',     'Curse of Rust',     'Every buckle and plate on you seems to soften.', '{"def": 0.2}', '{"def_pct": -0.10}', 10),
  ('clumsy',   'Curse of the Clumsy', 'Your feet catch on nothing at all.', '{"agi": 0.25}', '{"dodge": -0.03}', 10),
  ('fumbling', 'Curse of Fumbling', 'Your best blows always land a hair off.', '{}', '{"crit": -0.04, "crit_dmg": -0.15}', 8),
  ('dullness', 'Curse of Dullness', 'Nothing you learn quite sticks.', '{"intellect": 0.25}', '{"xp_pct": -0.15}', 8),
  ('misfortune', 'Curse of Misfortune', 'Coins slip through holes that are not there.', '{}', '{"gold_pct": -0.20, "loot_pct": -0.20}', 8),
  ('lead',     'Curse of Lead',     'Every step is a little heavier.', '{}', '{"hunt_speed": -0.15, "dodge": -0.02}', 7),
  ('silence',  'Curse of Silence',  'Words of power stick in your throat.', '{"intellect": 0.2}', '{"spell_pct": -0.12, "skill_pct": -0.08}', 7),
  ('hollow',   'Curse of the Hollow', 'Something drinks from you while you sleep.', '{"vit": 0.2, "str": 0.15}', '{"hp_pct": -0.05, "atk_pct": -0.04}', 6)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, stats = excluded.stats, fx = excluded.fx, weight = excluded.weight;

-- Puts a random curse, scaled to the item, on an inventory row (hidden until worn in a fight).
create or replace function public.curse_item(p_inv bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare lvl int; cu public.curses; st jsonb := '{}'; fx jsonb := '{}'; k text; v numeric; out jsonb;
begin
  select greatest(1, t.min_level) into lvl from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = p_inv;
  if lvl is null then return null; end if;
  select * into cu from public.curses order by -ln(greatest(1e-9, random())) / greatest(1, weight) limit 1;
  for k, v in select key, value::numeric from jsonb_each_text(cu.stats) loop
    st := st || jsonb_build_object(k, -greatest(1, round(v * lvl * (0.8 + random() * 0.4))));
  end loop;
  for k, v in select key, value::numeric from jsonb_each_text(cu.fx) loop
    fx := fx || jsonb_build_object(k, round(v * (1 + lvl / 40.0) * (0.8 + random()::numeric * 0.4), 3));
  end loop;
  out := jsonb_build_object('id', cu.id, 'name', cu.name, 'blurb', cu.blurb, 'stats', st, 'fx', fx, 'known', false);
  update public.inventory set curse = out where id = p_inv;
  return out;
end $$;

-- Curse effects join the skill tree and masteries (worn items only).
create or replace function public.perk_bonus(cid uuid, eff text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select sum(cp.rank * p.per_rank)
                     from public.character_perks cp join public.perks p on p.id = cp.perk_id
                    where cp.character_id = cid and p.effect = eff), 0)
       + coalesce((select sum((m.effects ->> eff)::numeric)
                     from public.character_masteries cm join public.masteries m on m.id = cm.mastery_id
                    where cm.character_id = cid and m.effects ? eff), 0)
       + coalesce((select sum((i.curse -> 'fx' ->> eff)::numeric)
                     from public.inventory i
                    where i.character_id = cid and i.curse is not null and i.equip_slot is not null
                      and coalesce(i.durability, 1) > 0 and i.curse -> 'fx' ? eff), 0)
$$;

-- Attribute, attack and armor penalties count in char_stats next to the item's bonuses.
do $$
declare src text; k text;
begin
  src := pg_get_functiondef('public.char_stats'::regproc);
  if position('i.curse' in src) = 0 then
    foreach k in array array['atk','def','str','agi','intellect','vit'] loop
      if position(format('coalesce((i.bonus->>''%s'')::numeric, 0)', k) in src) = 0 then
        raise exception 'char_stats changed: patch % by hand', k;
      end if;
      src := replace(src, format('coalesce((i.bonus->>''%s'')::numeric, 0)', k),
                          format('coalesce((i.bonus->>''%s'')::numeric, 0) + coalesce((i.curse->''stats''->>''%s'')::numeric, 0)', k, k));
    end loop;
    execute src;
  end if;
end $$;

-- A curse shows itself after the first fight you wear it in.
create or replace function public.battle_reveal_curses() returns trigger
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  if old.status <> 'active' or new.status = 'active' or new.character_id is null then return null; end if;
  for r in
    update public.inventory i set curse = i.curse || '{"known": true}'
      from public.item_templates t
     where t.id = i.item_id and i.character_id = new.character_id and i.equip_slot is not null
       and i.curse is not null and not coalesce((i.curse ->> 'known')::boolean, false)
    returning t.name, i.curse ->> 'name' as cname, i.curse ->> 'blurb' as blurb
  loop
    perform public.write_log(new.character_id, 'loss',
      format('A curse wakes in your %s: %s. %s Lift it at the Smith, or take it off.', r.name, r.cname, r.blurb));
  end loop;
  return null;
end $$;
drop trigger if exists battle_reveal_curses on public.battles;
create trigger battle_reveal_curses after update of status on public.battles
  for each row execute function public.battle_reveal_curses();

-- Lift a known curse at the Smith.
create or replace function public.curse_lift_cost(p_inv bigint) returns int
language sql stable security definer set search_path = public as $$
  select least(2000000000, greatest(200, round(t.value * 5 * coalesce(i.quality_mult, 1))))::int
    from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = p_inv
$$;
create or replace function public.lift_curse(p_inv bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('smith'); i public.inventory; cost int; nm text;
begin
  select * into i from public.inventory where id = p_inv and character_id = c.id for update;
  if i.id is null then raise exception 'Item not found'; end if;
  if i.curse is null then raise exception 'There is no curse on it'; end if;
  if not coalesce((i.curse ->> 'known')::boolean, false) then raise exception 'You know of no curse on it'; end if;
  cost := public.curse_lift_cost(i.id);
  if c.gold < cost then raise exception 'Lifting the curse costs % gold. You have %', cost, c.gold; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.characters set gold = gold - cost where id = c.id;
  update public.inventory set curse = null where id = i.id;
  select name into nm from public.item_templates where id = i.item_id;
  perform public.write_log(c.id, 'info', format('The smith burns the curse out of your %s for %s gold.', nm, cost));
end $$;
revoke execute on function public.lift_curse(bigint) from public, anon;
grant execute on function public.lift_curse(bigint) to authenticated;

-- ---------------------------------------------------------------------------
-- The Junk Dealer: new prices, and curses on what he sells
-- ---------------------------------------------------------------------------
create or replace function public.junk_refresh() returns bigint
language plpgsql security definer set search_path = public as $$
declare h bigint := public.junk_hour(); r record; t public.item_templates; s int := 0;
begin
  if exists (select 1 from public.junk_stock where hour = h) then return h; end if;
  perform pg_advisory_xact_lock(81726354);
  if exists (select 1 from public.junk_stock where hour = h) then return h; end if;
  delete from public.junk_stock where hour < h - 1;
  -- 3 oddities
  for t in select x.* from public.item_templates x where x.id like 'junk\_%' order by random() limit 3 loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'oddity', t.id, 1, 1, public.junk_item_price('oddity', t));
  end loop;
  -- 1 pawned find: a rare-or-better drop from anywhere
  for t in select x.* from public.item_templates x
            where x.rarity in ('rare', 'epic', 'legendary') and x.slot not in ('tome', 'tool', 'mount', 'arrows')
              and x.id not like 'junk\_%' and x.id not in (select item_id from public.shop_stock)
            order by random() limit 1 loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'find', t.id, 1, 1, public.junk_item_price('find', t));
  end loop;
  -- 1 bundle of consumables (brews no shop sells are twice as likely)
  for r in select id, price from public.consumables order by random() * (case when brewed_only then 0.5 else 1 end) limit 1 loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'consumable', r.id, 2 + floor(random() * 4)::int, 2, 0);
    update public.junk_stock set price = greatest(5, round(r.price * qty * 0.9 * (case when (select brewed_only from public.consumables where id = r.id) then 1.75 else 1 end)))
     where hour = h and slot = s;
  end loop;
  -- 1 bundle of materials, any tier
  for r in select id, value from public.resources order by random() limit 1 loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'resource', r.id, 3 + floor(random() * 8)::int, 3, 0);
    update public.junk_stock set price = greatest(2, round(r.value * qty * 2)) where hour = h and slot = s;
  end loop;
  return h;
end $$;

create or replace function public.junk_buy(p_slot int) returns text
language plpgsql security definer set search_path = public as $$
declare
  c public.characters := public.city_require('junk');
  h bigint := public.junk_refresh();
  s public.junk_stock;
  nm text;
  iid bigint;
begin
  select * into s from public.junk_stock where hour = h and slot = p_slot for update;
  if s.slot is null then raise exception 'He has nothing like that any more'; end if;
  if s.stock <= 0 then raise exception 'Sold out. He gets new junk at the top of the hour'; end if;
  if c.gold < s.price then raise exception 'That costs % gold. You have %', s.price, c.gold; end if;
  if s.kind in ('oddity', 'find') then
    if public.bag_used(c.id) + 1 > public.bag_capacity(c.id) then raise exception 'Your bag is full'; end if;
    iid := public.roll_item(c.id, s.ref);
    if iid is not null and random() < (case when s.kind = 'oddity' then 0.35 else 0.25 end) then
      perform public.curse_item(iid);
    end if;
    select name into nm from public.item_templates where id = s.ref;
  elsif s.kind = 'consumable' then
    insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, s.ref, s.qty)
    on conflict (character_id, consumable_id) do update set qty = public.character_consumables.qty + excluded.qty;
    select s.qty || ' × ' || name into nm from public.consumables where id = s.ref;
  else
    perform public.res_add(c.id, s.ref, s.qty);
    select s.qty || ' × ' || name into nm from public.resources where id = s.ref;
  end if;
  update public.junk_stock set stock = stock - 1 where hour = s.hour and slot = s.slot;
  update public.characters set gold = gold - s.price where id = c.id;
  perform public.write_log(c.id, 'loot', format('You buy %s from the Junk Dealer for %s gold.', nm, s.price));
  return nm;
end $$;

-- This hour's stock is re-priced now.
delete from public.junk_stock where hour >= public.junk_hour();

-- ---------------------------------------------------------------------------
-- The hero's state: known curses (and the price to lift them) on each item
-- ---------------------------------------------------------------------------
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'get_my_state_v099') then
    alter function public.get_my_state() rename to get_my_state_v099;
  end if;
end $$;
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare s jsonb;
begin
  s := public.get_my_state_v099()::jsonb;
  if s is null then return null; end if;
  if jsonb_typeof(s -> 'inventory') = 'array' and exists (
       select 1 from public.inventory i where i.character_id = (s -> 'character' ->> 'id')::uuid
          and i.curse is not null and coalesce((i.curse ->> 'known')::boolean, false)) then
    s := jsonb_set(s, '{inventory}', (
      select coalesce(jsonb_agg(case when i.curse is not null and coalesce((i.curse ->> 'known')::boolean, false)
                                     then e || jsonb_build_object('curse', i.curse, 'curse_lift', public.curse_lift_cost(i.id))
                                     else e end order by x.ord), '[]'::jsonb)
        from jsonb_array_elements(s -> 'inventory') with ordinality x(e, ord)
        left join public.inventory i on i.id = (x.e ->> 'id')::bigint));
  end if;
  return s::json;
end $$;
revoke execute on function public.get_my_state_v099() from public, anon, authenticated;
grant execute on function public.get_my_state() to authenticated;
revoke execute on function public.curse_item(bigint), public.battle_reveal_curses(), public.curse_lift_cost(bigint),
  public.junk_item_price(text, public.item_templates) from public, anon, authenticated;
revoke execute on function public.junk_refresh() from public, anon, authenticated;
