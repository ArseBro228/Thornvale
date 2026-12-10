-- v0.11.7: craftable backpacks (Arsen's update 7, point 7). Numbers are guesses. Safe to run again.
-- * A new Workshop trade, "Gear", at the General Workshop (Tilda Brandt): bags, belts and other kit.
-- * Seven backpacks, one per tier, made by Leatherworking from leather, planks (the frame) and,
--   from tier 3, ingots (buckles): 6 to 30 extra bag slots before quality and rarity.
--   Crafted packs roll quality and rarity like any crafted gear, so a good roll carries more.

alter table public.recipes drop constraint if exists recipes_kind_check;
alter table public.recipes add constraint recipes_kind_check
  check (kind = any (array['material', 'tool', 'medicine', 'weapon', 'armor', 'ammo', 'gear', 'jewelry']));  -- jewelry: 0081, listed so a re-run keeps working

-- Gear recipes go to the General Workshop.
create or replace function public.recipe_station(r public.recipes) returns text
language sql stable set search_path = public as $$
  select case
    when r.kind = 'ammo' then 'ranged'
    when r.kind = 'gear' then 'general'
    when r.kind = 'material' and r.out_id like 'essence%' then 'arcane'
    when r.kind in ('weapon', 'armor') then coalesce((
      select case
        when t.slot = 'weapon' and t.wtype = 'bow' then 'ranged'
        when t.slot = 'weapon' and t.wtype in ('staff', 'wand', 'grimoire') then 'arcane'
        when t.slot = 'weapon' then 'melee'
        when t.slot = 'shield' then 'melee'
        when t.armor_type = 'light' then 'ranged'
        when t.armor_type = 'robe' then 'arcane'
        else 'melee' end
      from public.item_templates t where t.id = r.out_id), 'melee')
    else 'general' end
$$;

insert into public.item_templates (id, name, slot, rarity, min_level, capacity, value, flavor) values
  ('craft_pack_1', 'Hide Satchel',            'backpack', 'common',   1,  6,   20, 'Stitched from the first hides you ever took. It smells like it.'),
  ('craft_pack_2', 'Leather Rucksack',        'backpack', 'common',   5,  9,   60, 'Two straps, one flap, no complaints.'),
  ('craft_pack_3', 'Buckled Haversack',       'backpack', 'common',  10, 12,  150, 'Brass buckles keep the rain and the thieves out, mostly.'),
  ('craft_pack_4', 'Framed Pack',             'backpack', 'uncommon', 15, 16,  360, 'An ash frame spreads the weight across your back.'),
  ('craft_pack_5', 'Explorer''s Pack',        'backpack', 'uncommon', 20, 20,  800, 'More pockets than anyone can remember the purpose of.'),
  ('craft_pack_6', 'Expedition Frame Pack',   'backpack', 'rare',     25, 25, 1700, 'Built for months on the road and the odd dragon''s hoard.'),
  ('craft_pack_7', 'Thornhide Trekker''s Pack','backpack', 'rare',    30, 30, 3500, 'Thornbeast leather on a steel frame. It will outlive you.')
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level,
  capacity = excluded.capacity, value = excluded.value, flavor = excluded.flavor;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_craft_pack_' || t, i.name, 'gear', 'item', i.id, 1,
       case when t >= 3 then jsonb_build_object('leather_' || t, 3 + t, 'plank_' || t, 1 + t / 3, 'ingot_' || t, 1 + t / 4)
            else jsonb_build_object('leather_' || t, 3 + t, 'plank_' || t, 1) end,
       round(60 * power(t, 1.7))::int, t, 700 + t, 'leatherworking', public.prof_need(t), 'general'
  from generate_series(1, 7) t join public.item_templates i on i.id = 'craft_pack_' || t
on conflict (id) do update set name = excluded.name, kind = excluded.kind, inputs = excluded.inputs, gold = excluded.gold,
  tier = excluded.tier, sort = excluded.sort, prof = excluded.prof, prof_level = excluded.prof_level, station = excluded.station;
