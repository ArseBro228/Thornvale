-- v0.12.2: tool slots and the Toolmaker (Arsen's update 7, point 12). Numbers are guesses.
-- Safe to run again.
-- * Every tool has its own equipment slot (Tools row on the Hero tab). Only worn tools work, and worn
--   tools take no bag room. On the first run every hero's best usable tool of each kind is put on.
-- * 8 new tool kinds next to the pickaxe, woodaxe and sickle: skinning knife (Skinning), smithing
--   hammer (Smithing), carpenter's saw (Woodworking), tanner's knife (Leatherworking), tailor's
--   needle (Tailoring), mortar and pestle (Alchemy), gem chisel (Gemcutting), enchanter's rod
--   (Enchanting). Seven tiers each, made at the General Workshop.
-- * Skinning knife: +2% hide chance per tier. Crafting tools, for the matching trade: the workshop
--   fee is 4% lower per tier, and resources and brews have a 3% chance per tier to come out one extra.
-- * The Toolmaker (Hearthmoor market and every guild city) sells plain tier-1 tools of every kind
--   and tier-2 pickaxes, woodaxes and sickles (they moved here from the Weaponsmith).

alter table public.item_templates drop constraint if exists item_templates_tool_kind_check;
alter table public.item_templates add constraint item_templates_tool_kind_check check (tool_kind = any (array[
  'pick', 'axe', 'sickle', 'skinknife', 'hammer', 'saw', 'knife', 'needle', 'mortar', 'chisel', 'rod']));
alter table public.inventory drop constraint if exists inventory_equip_slot_check;
alter table public.inventory add constraint inventory_equip_slot_check check (equip_slot = any (array[
  'head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'ring1', 'ring2', 'necklace', 'artifact', 'hand1', 'hand2',
  'backpack', 'belt', 'mount',
  'tool_pick', 'tool_axe', 'tool_sickle', 'tool_skinknife', 'tool_hammer', 'tool_saw', 'tool_knife', 'tool_needle',
  'tool_mortar', 'tool_chisel', 'tool_rod']));

-- Which trade each tool serves.
create or replace function public.tool_prof(p_kind text) returns text language sql immutable as $$
  select case p_kind when 'pick' then 'mining' when 'axe' then 'woodcutting' when 'sickle' then 'herbalism'
    when 'skinknife' then 'skinning' when 'hammer' then 'smithing' when 'saw' then 'woodworking' when 'knife' then 'leatherworking'
    when 'needle' then 'tailoring' when 'mortar' then 'alchemy' when 'chisel' then 'gemcutting' when 'rod' then 'enchanting' end
$$;
create or replace function public.prof_tool(p_prof text) returns text language sql immutable as $$
  select case p_prof when 'mining' then 'pick' when 'woodcutting' then 'axe' when 'herbalism' then 'sickle'
    when 'skinning' then 'skinknife' when 'smithing' then 'hammer' when 'woodworking' then 'saw' when 'leatherworking' then 'knife'
    when 'tailoring' then 'needle' when 'alchemy' then 'mortar' when 'gemcutting' then 'chisel' when 'enchanting' then 'rod' end
$$;

with tier(n, metal) as (values (1, 'Copper'), (2, 'Iron'), (3, 'Silver'), (4, 'Blackiron'), (5, 'Starsilver'), (6, 'Emberite'), (7, 'Thornheart')),
kind(k, noun, flavor) as (values
  ('skinknife', 'Skinning Knife', 'Thin, curved and wickedly sharp. Takes the hide, leaves the rest.'),
  ('hammer', 'Smithing Hammer', 'The face is worn bright from a thousand blows.'),
  ('saw', 'Carpenter''s Saw', 'Its teeth were set by someone who cared.'),
  ('knife', 'Tanner''s Knife', 'A broad blade for scraping and cutting leather.'),
  ('needle', 'Tailor''s Needle', 'A needle case, thread and a thimble that fits.'),
  ('mortar', 'Mortar and Pestle', 'Stained a dozen colours by a thousand brews.'),
  ('chisel', 'Gem Chisel', 'A fine point and a steady hand, sold separately.'),
  ('rod', 'Enchanter''s Rod', 'A wand that does nothing on its own, and everything in the right hands.'))
insert into public.item_templates (id, name, slot, rarity, min_level, value, tool_kind, tool_tier, prof, prof_level, flavor)
select 'tool_' || k.k || '_' || t.n, t.metal || ' ' || k.noun, 'tool', 'common', 1, (12 * power(2, t.n - 1))::int,
       k.k, t.n, public.tool_prof(k.k), public.prof_need(t.n), k.flavor
  from tier t cross join kind k
on conflict (id) do update set name = excluded.name, value = excluded.value, tool_kind = excluded.tool_kind, tool_tier = excluded.tool_tier,
  prof = excluded.prof, prof_level = excluded.prof_level, flavor = excluded.flavor;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, 'tool', 'item', t.id, 1,
       case when t.tool_kind = 'rod' then jsonb_build_object('plank_' || t.tool_tier, 2, 'essence_' || t.tool_tier, 1)
            when t.tool_kind in ('knife', 'skinknife', 'chisel', 'needle') then jsonb_build_object('ingot_' || t.tool_tier, 2, 'leather_' || t.tool_tier, 1)
            else jsonb_build_object('ingot_' || t.tool_tier, 3, 'plank_' || t.tool_tier, 1) end,
       (select r.gold from public.recipes r where r.id = 'r_tool_pick_' || t.tool_tier),
       t.tool_tier, 200 + t.tool_tier * 20 + array_position(array['skinknife','hammer','saw','knife','needle','mortar','chisel','rod'], t.tool_kind),
       case when t.tool_kind = 'rod' then 'woodworking' else 'smithing' end, public.prof_need(t.tool_tier), 'general'
  from public.item_templates t
 where t.slot = 'tool' and t.tool_kind not in ('pick', 'axe', 'sickle')
on conflict (id) do update set name = excluded.name, inputs = excluded.inputs, gold = excluded.gold, tier = excluded.tier,
  sort = excluded.sort, prof = excluded.prof, prof_level = excluded.prof_level, station = excluded.station;

-- The Toolmaker.
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
select replace(s.id, 'weapons', 'tools'), s.city, 'Toolmaker', 'shop', 'toolmaker', s.area, s.x - 3, s.y + 3,
       'Plain starter tools for every trade: picks and axes, knives and needles, hammers, saws and the rest.', s.sort + 5
  from public.city_spots s where s.kind = 'shop' and s.npc = 'weaponsmith'
on conflict (id) do nothing;

do $$
declare src text;
begin
  src := pg_get_functiondef('public.city_make_town'::regproc);
  if position('''toolmaker''' in src) = 0 then
    if position('(p || ''curios'', z, ''Curio shop''' in src) = 0 then raise exception 'city_make_town changed: add the Toolmaker by hand'; end if;
    src := replace(src, '(p || ''curios'', z, ''Curio shop''',
      '(p || ''tools'', z, ''Toolmaker'', ''shop'', ''toolmaker'', ''market'', 22, 43, ''Plain starter tools for every trade.'', 13),' || chr(10)
      || '    (p || ''curios'', z, ''Curio shop''');
    execute src;
  end if;
end $$;

delete from public.shop_stock where npc = 'weaponsmith' and item_id in (select id from public.item_templates where slot = 'tool');
insert into public.shop_stock (npc, item_id, price, sort)
select 'toolmaker', t.id, public.shop_price(t), t.tool_tier * 100 + array_position(array['pick','axe','sickle','skinknife','hammer','saw','knife','needle','mortar','chisel','rod'], t.tool_kind)
  from public.item_templates t
 where t.slot = 'tool' and (t.tool_tier = 1 or (t.tool_tier = 2 and t.tool_kind in ('pick', 'axe', 'sickle')))
on conflict (npc, item_id) do update set price = excluded.price, sort = excluded.sort;

-- Tools are worn in their own slot.
create or replace function public.equip_slots_for(p_slot text) returns text[] language sql immutable as $$
  select case p_slot
    when 'weapon' then array['hand1','hand2']
    when 'shield' then array['hand2','hand1']
    when 'arrows' then array['hand2','hand1']
    when 'ring' then array['ring1','ring2']
    when 'tome' then array[]::text[]
    when 'tool' then array[]::text[]
    else array[p_slot] end
$$;

do $$
begin
  if to_regproc('public.equip_item_v0110') is null then
    alter function public.equip_item(bigint, text) rename to equip_item_v0110;
  end if;
end $$;
create or replace function public.equip_item(p_inventory_id bigint, p_slot text default null) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.item_templates; err text; target text;
begin
  c := public.my_character();
  select it.* into t from public.inventory i join public.item_templates it on it.id = i.item_id
   where i.id = p_inventory_id and i.character_id = c.id;
  if t.id is null then raise exception 'Item not found'; end if;
  if t.slot <> 'tool' then perform public.equip_item_v0110(p_inventory_id, p_slot); return; end if;
  if c.action = 'gather' then raise exception 'Finish gathering first'; end if;
  err := public.gear_req_error(c.id, t);
  if err is not null then raise exception '%', err; end if;
  target := 'tool_' || t.tool_kind;
  update public.inventory set equip_slot = null where character_id = c.id and equip_slot = target and id <> p_inventory_id;
  update public.inventory set equip_slot = target where id = p_inventory_id;
end $$;
grant execute on function public.equip_item(bigint, text) to authenticated;
revoke execute on function public.equip_item_v0110(bigint, text) from public, anon;
revoke execute on function public.equip_item_v0110(bigint, text) from authenticated;

-- Tier of the worn tool of a kind (0 = none).
create or replace function public.tool_tier(cid uuid, p_kind text) returns int
language sql stable security definer set search_path = public as $$
  select coalesce((select max(t.tool_tier) from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equip_slot = 'tool_' || p_kind), 0)
$$;

-- Gathering uses the worn pickaxe, woodaxe or sickle only.
create or replace function public.gather_tool(cid uuid, p_kind text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((
    select jsonb_build_object('name', t.name, 'tier', t.tool_tier, 'right', true)
      from public.inventory i join public.item_templates t on t.id = i.item_id
     where i.character_id = cid and i.equip_slot = 'tool_' || p_kind
     limit 1), jsonb_build_object('name', 'your bare hands', 'tier', 0, 'right', false))
$$;

-- First run: put on each hero's best usable tool of each kind.
do $$
begin
  if not exists (select 1 from public.price_flags where id = 'v0122_tools_worn') then
    update public.inventory i set equip_slot = 'tool_' || x.tool_kind
      from (select distinct on (i2.character_id, t.tool_kind) i2.id, t.tool_kind
              from public.inventory i2 join public.item_templates t on t.id = i2.item_id
             where t.slot = 'tool' and i2.equip_slot is null
               and public.prof_level(i2.character_id, t.prof) >= t.prof_level
               and not exists (select 1 from public.inventory w where w.character_id = i2.character_id and w.equip_slot = 'tool_' || t.tool_kind)
             order by i2.character_id, t.tool_kind, t.tool_tier desc, i2.id) x
     where i.id = x.id;
    insert into public.price_flags (id) values ('v0122_tools_worn');
  end if;
end $$;

-- Skinning knife: +2% hide chance per tier.
do $$
declare src text; old text := 'random() < 0.35 + 0.003 * sk then';
begin
  src := pg_get_functiondef('public.battle_material_drop'::regproc);
  if position('skinknife' in src) = 0 then
    if position(old in src) = 0 then raise exception 'battle_material_drop changed: add the skinning knife by hand'; end if;
    src := replace(src, old, 'random() < 0.35 + 0.003 * sk + 0.02 * public.tool_tier(new.character_id, ''skinknife'') then');
    execute src;
  end if;
end $$;

-- Crafting tools: cheaper work and a chance of one extra resource or brew.
do $$
begin
  if to_regproc('public.craft_v0110') is null then
    alter function public.craft(text, integer) rename to craft_v0110;
  end if;
end $$;
create or replace function public.craft(p_recipe text, p_times integer default 1) returns integer
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); r public.recipes; tier int; made int; extra int := 0; back bigint; n int;
begin
  select * into r from public.recipes where id = p_recipe;
  tier := case when r.id is null then 0 else public.tool_tier(c.id, public.prof_tool(r.prof)) end;
  made := public.craft_v0110(p_recipe, p_times);
  if tier > 0 and made > 0 then
    n := greatest(1, least(20, coalesce(p_times, 1)));
    back := floor(r.gold::bigint * n * 0.04 * tier);
    if back > 0 then update public.characters set gold = gold + back where id = c.id; end if;
    if r.out_kind in ('resource', 'consumable') then
      select count(*) into extra from generate_series(1, n) where random() < 0.03 * tier;
      if extra > 0 then
        if r.out_kind = 'resource' then perform public.res_add(c.id, r.out_id, extra);
        else
          insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, r.out_id, extra)
          on conflict (character_id, consumable_id) do update set qty = character_consumables.qty + extra;
        end if;
        made := made + extra;
      end if;
    end if;
    perform public.write_log(c.id, 'loot', format('Your %s saved you %s gold%s.',
      (select t.name from public.inventory i join public.item_templates t on t.id = i.item_id
        where i.character_id = c.id and i.equip_slot = 'tool_' || public.prof_tool(r.prof) limit 1),
      back, case when extra > 0 then format(' and made %s extra', extra) else '' end));
  end if;
  return made;
end $$;
grant execute on function public.craft(text, integer) to authenticated;
revoke execute on function public.craft_v0110(text, integer) from public, anon, authenticated;
